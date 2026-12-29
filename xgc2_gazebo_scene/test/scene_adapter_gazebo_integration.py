#!/usr/lib/xgc/xrpc/python/bin/python3
"""Isolated adapter/Gazebo acceptance with a 16-obstacle scene.

Compare Gazebo model poses and the indexed geometry in the ROS snapshot.
No planner or control node is started.
All processes, ROS/Gazebo masters, files and save targets belong to this run.
"""

import argparse
from collections import Counter
import copy
import json
import math
import os
from pathlib import Path
import shutil
import signal
import socket
import subprocess
import time
import uuid
import xmlrpc.client
import xml.etree.ElementTree as ET

import roslib.packages
import rospkg
import rospy
import yaml
from gazebo_msgs.srv import GetModelState
from std_msgs.msg import String
from xgc2_geometry_msgs.msg import SceneSnapshot
from xgc_math.geometry import decode_geometry
from xgc_xrpc.http import Client, Limits
from xgc_xrpc.reference import ServiceRef
from xgc_xrpc.runtime import Runtime


def example_scene():
    shapes = [
        {'type': 'box', 'size': [1.0, 1.25, 1.5]},
        {'type': 'sphere', 'radius': 0.6},
        {'type': 'cylinder', 'height': 1.75, 'radius': 0.5},
        {'type': 'convex', 'vertices': [[0, 0, 0], [1, 0, 0], [0, 1, 0], [0, 0, 1]],
         'triangles': [0, 1, 2, 0, 3, 1, 0, 2, 3, 1, 3, 2]},
    ]
    obstacles = []
    for row in range(4):
        for col, shape in enumerate(shapes):
            obstacles.append({
                'id': 'shape-{}-{}'.format(shape['type'], row),
                'pose': {'position': [col * 4, row * 4, 2]},
                'parts': [{'id': 'body', 'geometry': shape}],
                'motion': {'type': 'hold'},
            })
    return {'schema': 'xgc2.scene.v1', 'id': 'scene-acceptance', 'frame': 'world', 'obstacles': obstacles}


def free_ports():
    sockets = [socket.socket(), socket.socket()]
    try:
        for sock in sockets:
            for _ in range(100):
                try:
                    sock.bind(('127.0.0.1', 20000 + uuid.uuid4().int % 20001))
                    break
                except OSError:
                    continue
            else:
                raise RuntimeError('No private master port available in 20000-40000')
        return [sock.getsockname()[1] for sock in sockets]
    finally:
        for sock in sockets:
            sock.close()


def model_name(oid):
    return 'xgc2_obstacle_scene_' + oid.encode('utf-8').hex()


def vector(value):
    return [value.x, value.y, value.z]


def close(left, right, tolerance=2e-6):
    assert len(left) == len(right)
    assert all(math.isclose(a, b, abs_tol=tolerance, rel_tol=0) for a, b in zip(left, right)), (left, right)


class Integration:
    def __init__(self, scene_file, evidence):
        self.evidence = evidence
        self.evidence.mkdir(mode=0o700, parents=True, exist_ok=False)
        self.source = evidence / 'scene.yaml'
        if scene_file is None:
            self.source.write_text(json.dumps(example_scene(), indent=2) + '\n', encoding='utf-8')
        else:
            shutil.copyfile(scene_file, self.source)
        self.processes = {}
        self.logs = []
        self.events = []
        self.ros_port, self.gazebo_port = free_ports()
        os.environ['ROS_MASTER_URI'] = 'http://127.0.0.1:{}'.format(self.ros_port)
        os.environ['GAZEBO_MASTER_URI'] = 'http://127.0.0.1:{}'.format(self.gazebo_port)
        os.environ['GAZEBO_MODEL_DATABASE_URI'] = ''
        os.environ['GAZEBO_IP'] = '127.0.0.1'
        os.environ['ROS_LOG_DIR'] = str(evidence / 'ros-log')
        os.environ['ROS_HOME'] = str(evidence / 'ros-home')
        os.environ['ROS_IP'] = '127.0.0.1'
        os.environ.pop('ROS_HOSTNAME', None)
        os.environ.pop('XGC_SIM_SOCKET_PATH', None)
        self.target_id = 'scene-integration'
        self.run_id = uuid.uuid4().hex
        self.world_socket = evidence / 'world.sock'
        self.lidar_socket = evidence / 'lidar.sock'
        self.adapter_socket = evidence / 'scene.sock'
        self.xrpc = self.scene_client = None
        self.packages = rospkg.RosPack()
        source_world = Path(self.packages.get_path('gazebo_sim_worlds')) / 'worlds/scene_editable/scene_editable.world'
        assert source_world.is_file(), 'Source the updated Gazebo scenes overlay before running: ' + str(source_world)
        try:
            nodes = roslib.packages.find_node('xgc_scene_ros1_adapter', 'xgc2_scene_adapter',
                                             rospack=self.packages)
        except rospkg.ResourceNotFound:
            nodes = []
        assert nodes, 'Install ros-noetic-xgc-scene-adapter and source its overlay: xgc2_scene_adapter is absent'
        self.scene_adapter = Path(nodes[0])
        self.world = evidence / 'prepared-world.world'
        sdf = ET.parse(source_world)
        plugin = ET.SubElement(sdf.getroot().find('world'), 'plugin',
                               {'name': 'xgc2_simulation', 'filename': 'libxgc2_simulation_world.so'})
        for key, value in (('socket_path', self.world_socket), ('target_id', self.target_id),
                           ('resource_root', evidence), ('configuration_revision', 1)):
            ET.SubElement(plugin, key).text = str(value)
        sdf.write(self.world, encoding='utf-8', xml_declaration=True)

    def start(self, name, args):
        log = (self.evidence / (name + '.log')).open('wb')
        self.logs.append(log)
        process = subprocess.Popen(args, stdout=log, stderr=subprocess.STDOUT, start_new_session=True)
        self.processes[process] = name
        self.events.append({'process': name, 'pid': process.pid, 'argv': [str(arg) for arg in args]})
        return process

    def stop(self, process):
        self.processes.pop(process)
        if process.poll() is not None:
            process.wait()
            return
        # A failed assertion may leave the simulator suspended by a fault test.
        os.killpg(process.pid, signal.SIGCONT)
        for sig in (signal.SIGINT, signal.SIGTERM, signal.SIGKILL):
            os.killpg(process.pid, sig)
            try:
                process.wait(timeout=5)
                return
            except subprocess.TimeoutExpired:
                pass

    def check_processes(self):
        for process, name in self.processes.items():
            status = process.poll()
            if status is not None:
                last = self.events[-1]
                raise RuntimeError('{} exited with status {} after {} at revision {}. See {}.log'.format(
                    name, status, last.get('operation', 'startup'), last.get('revision', 'unknown'), name))

    def wait_for(self, predicate, description, timeout=20):
        deadline = time.monotonic() + timeout
        last_error = None
        while time.monotonic() < deadline:
            self.check_processes()
            try:
                result = predicate()
                if result:
                    return result
            except (AssertionError, rospy.ROSException, OSError) as error:
                last_error = str(error)
            time.sleep(0.03)
        raise AssertionError('{} timed out: {}'.format(description, last_error))

    def discover(self, path, service):
        self.wait_for(path.exists, service + ' socket', timeout=35)
        discovery = Client(str(path), runtime=self.xrpc, limits=Limits(call_timeout=35))
        try:
            description = discovery.json('/v1/describe?wait_ready_ms=30000', method='GET', timeout=35)
        finally:
            discovery.close()
        assert description['ready'] and description['service'] == service, description
        owner = description['facts'] if service == 'xgc2.simulation' else description
        reference = ServiceRef.from_dict(owner['service_ref']).validate()
        assert reference.service == service and reference.api_version == description['api_version'] == 'v1'
        assert reference.instance_id == description['instance_id'] and reference.target_id == self.target_id
        assert reference.profile == 'http.v1' and reference.endpoint.kind == 'unix'
        assert reference.endpoint.address == str(path)
        return reference

    def start_gazebo(self):
        self.gzserver = self.start('gazebo', [
            'gzserver', '--verbose', '-s', 'libgazebo_ros_api_plugin.so',
            '-s', 'libxgc2_gazebo_scene_system.so', str(self.world)])
        self.world_ref = self.discover(self.world_socket, 'xgc2.simulation')

        def model_service_ready():
            rospy.wait_for_service('/gazebo/get_model_state', timeout=0.2)
            return True

        self.wait_for(model_service_ready, 'Gazebo model service', timeout=30)
        self.get_model = rospy.ServiceProxy('/gazebo/get_model_state', GetModelState)

    def start_adapter(self, source, suffix=''):
        self.adapter = self.start('adapter' + suffix, [
            str(self.scene_adapter), '--socket-path', str(self.adapter_socket),
            '--target-id', self.target_id, '--run-id', self.run_id,
            '--node-name', 'scene_adapter_' + self.run_id,
            '--ros-master-uri', os.environ['ROS_MASTER_URI'], '--ros-ip', '127.0.0.1',
            '__ns:=/xgc/scene', '_scene_file:=' + str(source),
            '_save_directory:=' + str(self.evidence), '_profile:=gazebo',
            '_target_id:=' + self.target_id, '_xrpc_socket:=' + str(self.adapter_socket),
            '_simulation_endpoint:=' + str(self.world_socket),
            '_lidar_xrpc_socket:=' + str(self.lidar_socket)])
        reference = self.discover(self.adapter_socket, 'xgc2.scene.authoring')
        self.scene_client = Client.from_service(
            reference, runtime=self.xrpc, local_target=self.target_id,
            limits=Limits(body_bytes=8*1024*1024, response_bytes=8*1024*1024+65536, call_timeout=60))
        self.envelope = self.command('get')

    def command(self, operation, expected=None, request_id=None, success=True, **fields):
        self.check_processes()
        command = {'operation': operation}
        if operation != 'get':
            current = expected or self.envelope
            command.update(expectedEpoch=current['epoch'], expectedRevision=current['revision'])
        command.update(fields)
        started = time.monotonic()
        if operation == 'get':
            envelope = self.scene_client.json('/v1/scene', method='GET')
        else:
            envelope = self.scene_client.json('/v1/commands', command,
                                              request_id=request_id or uuid.uuid4().hex, timeout=60)
        succeeded = True if operation == 'get' else envelope['success']
        self.events.append({'operation': operation, 'success': succeeded,
                            'revision': envelope.get('revision'), 'seconds': time.monotonic() - started,
                            'error': envelope.get('error')})
        assert succeeded == success, {
            'operation': operation, 'success': succeeded, 'error': envelope.get('error'),
            'revision': envelope.get('revision'), 'consumers': envelope.get('consumers')}
        self.envelope = envelope
        return envelope

    def verify_collisions(self, document):
        """Check actual Gazebo poses and the published geometry table."""
        for item in document['obstacles']:
            state = self.get_model(model_name(item['id']), 'world')
            assert state.success, state.status_message
            close(vector(state.pose.position), item['pose']['position'])
            q = state.pose.orientation
            actual_q = [q.x, q.y, q.z, q.w]
            assert abs(abs(sum(a*b for a, b in zip(actual_q, item['pose']['orientation']))) - 1) < 1e-6
        observed = rospy.wait_for_message('/xgc/scene/snapshot', SceneSnapshot, timeout=3)
        assert observed.header.frame_id == document['frame']
        assert observed.epoch == self.envelope['epoch'] and observed.revision == self.envelope['revision']
        assert {item.id for item in observed.obstacles} == {item['id'] for item in document['obstacles']}
        for item in observed.obstacles:
            expected = next(value for value in document['obstacles'] if value['id'] == item.id)
            assert len(item.parts) == len(expected['parts'])
            for part, original in zip(item.parts, expected['parts']):
                assert part.id == original['id']
                geometry = observed.geometries[part.geometry_index]
                assert decode_geometry(geometry.type, geometry.parameters) == original['geometry']
        return True

    def wait_applied(self):
        expected = self.envelope

        def applied():
            current = self.scene_client.json('/v1/scene', method='GET', timeout=5)
            assert current['epoch'] == expected['epoch'] and current['revision'] == expected['revision']
            assert current['synchronized'], current['consumers']
            consumer, = current['consumers']
            assert consumer['consumer'] == 'gazebo' and consumer['applied']
            assert consumer['epoch'] == expected['epoch'] and consumer['revision'] == expected['revision']
            assert consumer['instance_id'] == self.world_ref.instance_id
            assert consumer['playing'] == expected['playing']
            assert current['document'] == expected['document']
            return current

        self.envelope = self.wait_for(applied, 'native scene application', timeout=35)

    def verify_current(self):
        self.wait_applied()
        self.wait_for(lambda: self.verify_collisions(self.envelope['document']), 'physical scene convergence')

    def suspend_world(self):
        os.killpg(self.gzserver.pid, signal.SIGSTOP)
        _, status = os.waitpid(self.gzserver.pid, os.WUNTRACED)
        assert os.WIFSTOPPED(status)

    def verify_pending(self, previous):
        current = self.envelope
        assert current['epoch'] == previous['epoch'] and current['revision'] > previous['revision']
        assert not current['synchronized'] and current['syncRetryable']
        consumer, = current['consumers']
        assert consumer['consumer'] == 'gazebo' and not consumer['applied']
        assert consumer['epoch'] == current['epoch'] and consumer['revision'] == current['revision']

    def run(self):
        self.start('roscore', ['roscore', '-p', str(self.ros_port)])
        master = xmlrpc.client.ServerProxy(os.environ['ROS_MASTER_URI'])
        self.wait_for(lambda: master.getPid('/scene_integration')[0] == 1, 'private ROS master')
        rospy.init_node('scene_integration', anonymous=True, disable_signals=True)
        rospy.set_param('/use_sim_time', True)
        self.xrpc = Runtime(blocking_workers=1, max_calls=4)
        self.start_gazebo()
        self.start_adapter(self.source)
        original = copy.deepcopy(self.envelope)
        counts = Counter(part['geometry']['type'] for body in original['document']['obstacles'] for part in body['parts'])
        assert counts == {'box': 4, 'sphere': 4, 'cylinder': 4, 'convex': 4}, counts
        self.verify_current()
        # Both late subscribers must receive the accepted initial scene immediately.
        late_document = json.loads(rospy.wait_for_message('/xgc/scene/document', String, timeout=3).data)
        for service in ('configure_motions', 'stop_motions'):
            assert master.lookupService('/scene_integration', '/xgc2/gazebo/obstacles/' + service)[0] != 1
        self.events.append({'motion_authority': 'collision observer exposes no motion ROS services'})

        late_snapshot = rospy.wait_for_message('/xgc/scene/snapshot', SceneSnapshot, timeout=3)
        assert late_document['epoch'] == late_snapshot.epoch == original['epoch']
        assert len(late_snapshot.obstacles) == 16

        box = {'id': 'online-box', 'name': 'Online box', 'pose': {'position': [25, -4, 1.5], 'orientation': [0, 0, 0, 1]},
               'parts': [{'id': 'body', 'geometry': {'type': 'box', 'size': [1, 2, 3]}}], 'motion': {'type': 'hold'}}
        add_id = uuid.uuid4().hex
        self.command('add', obstacle=box, request_id=add_id)
        added_revision = self.envelope['revision']
        self.command('add', obstacle=box, request_id=add_id, expected=original)
        assert self.envelope['revision'] == added_revision
        self.verify_current()
        box['pose'] = {'position': [26, -3, 2], 'orientation': [0, 0, math.sin(0.2), math.cos(0.2)]}
        self.command('update', obstacle=box)
        self.verify_current()
        box['parts'][0]['geometry']['size'] = [2.5, 1.25, 3.5]
        self.command('update', obstacle=box)
        self.verify_current()
        # Reapply after a same-name replacement before any explicit deletion.
        # A delayed Gazebo delete must not detach the resized model.
        self.command('resync')
        self.verify_current()
        self.command('delete', id='online-box', expected=original, success=False)
        assert len(self.envelope['document']['obstacles']) == 17
        removed = original['document']['obstacles'][7]['id']
        self.command('delete', id=removed)
        self.verify_current()
        assert not self.get_model(model_name(removed), 'world').success
        self.command('undo')
        self.verify_current()
        self.command('redo')
        self.verify_current()
        self.command('undo')
        self.verify_current()
        self.command('save')
        assert not self.envelope['dirty']
        assert yaml.safe_load(self.source.read_text()) == self.envelope['document']

        box['motion'] = {'type': 'constant_twist', 'linear': [0.5, 0, 0], 'angular': [0, 0, 0]}
        self.command('update', obstacle=box)
        self.verify_current()
        self.command('play')
        self.wait_applied()
        initial_x = box['pose']['position'][0]
        self.wait_for(lambda: self.get_model(model_name('online-box'), 'world').pose.position.x > initial_x + 0.15,
                      'independent scene motion')
        self.command('pause')
        self.wait_applied()
        paused_x = self.get_model(model_name('online-box'), 'world').pose.position.x
        time.sleep(0.2)
        close([self.get_model(model_name('online-box'), 'world').pose.position.x], [paused_x])
        self.command('save')
        saved = yaml.safe_load(self.source.read_text())
        assert saved['obstacles'][-1]['pose']['position'][0] == initial_x
        assert paused_x > initial_x + 0.1
        self.command('reset')
        self.wait_applied()
        self.wait_for(lambda: abs(self.get_model(model_name('online-box'), 'world').pose.position.x - initial_x) < 1e-6,
                      'scene motion reset')

        previous_epoch = copy.deepcopy(self.envelope)
        self.scene_client.close()
        self.scene_client = None
        self.stop(self.adapter)
        self.wait_for(lambda: not self.adapter_socket.exists() and not self.lidar_socket.exists(),
                      'old scene adapter shutdown')
        self.start_adapter(self.source, '-reload')
        assert self.envelope['epoch'] != previous_epoch['epoch']
        assert self.envelope['document'] == saved
        self.verify_current()
        self.command('clear', expected=previous_epoch, success=False)

        # A local edit commits even while the world is stopped. Its retained
        # receipt stays pending after recovery. GET reports current application.
        self.suspend_world()
        before = self.envelope
        retry_id = uuid.uuid4().hex
        extra = copy.deepcopy(box)
        extra['id'] = 'after-recovery'
        extra['pose']['position'][1] += 8
        extra['motion'] = {'type': 'hold'}
        receipt = self.command('add', obstacle=extra, request_id=retry_id)
        self.verify_pending(before)
        assert receipt['document']['obstacles'][-1]['id'] == extra['id']
        assert yaml.safe_load(self.source.read_text()) == receipt['document']
        os.killpg(self.gzserver.pid, signal.SIGCONT)
        self.verify_current()
        retried = self.command('add', obstacle=extra, request_id=retry_id, expected=before)
        assert retried == receipt
        self.verify_current()

        # Explicit resync issues a fresh revision of the same accepted document.
        self.suspend_world()
        before = self.envelope
        extra['parts'][0]['geometry']['size'][0] = 4.25
        updated = self.command('update', obstacle=extra)
        self.verify_pending(before)
        assert updated['document']['obstacles'][-1]['parts'][0]['geometry'] == extra['parts'][0]['geometry']
        self.command('resync')
        self.verify_pending(updated)
        assert self.envelope['document'] == updated['document']
        assert self.envelope['dirty'] == updated['dirty']
        assert self.envelope['savedRevision'] == updated['savedRevision']
        os.killpg(self.gzserver.pid, signal.SIGCONT)
        self.verify_current()
        self.check_processes()
        self.events.append({'result': 'passed', 'original_geometry_counts': dict(counts),
                            'final_revision': self.envelope['revision'], 'ros_port': self.ros_port,
                            'gazebo_port': self.gazebo_port})

    def close(self):
        if self.scene_client is not None:
            self.scene_client.close()
        if self.xrpc is not None:
            self.xrpc.close()
        for process in reversed(tuple(self.processes)):
            self.stop(process)
        for log in self.logs:
            log.close()
        (self.evidence / 'result.json').write_text(json.dumps(self.events, indent=2) + '\n')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--scene-file', type=Path, help='Optional replacement for the built-in 16-obstacle scene')
    parser.add_argument('--evidence-dir', type=Path, required=True, help='New directory for logs and temporary scene saves')
    args = parser.parse_args()
    runner = Integration(args.scene_file, args.evidence_dir.resolve())
    try:
        runner.run()
        print('16-obstacle adapter/Gazebo integration passed:', runner.evidence)
    except Exception as error:
        runner.events.append({'result': 'failed', 'error': str(error)})
        raise
    finally:
        runner.close()


if __name__ == '__main__':
    main()
