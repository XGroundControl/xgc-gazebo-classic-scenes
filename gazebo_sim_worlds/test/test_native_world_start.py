import importlib.machinery
import json
import yaml
import importlib.util
from pathlib import Path
import tempfile
import unittest

path = Path(__file__).resolve().parents[1]/'scripts/native_world_start'
loader = importlib.machinery.SourceFileLoader('native_world_start', str(path))
spec = importlib.util.spec_from_loader(loader.name, loader)
entry = importlib.util.module_from_spec(spec); loader.exec_module(entry)

WORLD = '<sdf version="1.6"><world name="fixture"><plugin name="native" filename="libxgc2_simulation_world.so"><socket_path>/private/world.sock</socket_path><target_id>fixture</target_id><resource_root>/private/resources</resource_root></plugin></world></sdf>'

class NativeWorldStartTest(unittest.TestCase):
    def test_explicit_world_exec_and_user_data_plugins(self):
        with tempfile.TemporaryDirectory() as directory:
            world = Path(directory)/'world.sdf'; world.write_text(WORLD)
            vrpn = Path(directory)/'vrpn.yaml'; vrpn.write_text('target: fixture\n')
            environment = {'PATH': '/usr/bin:/bin', 'XGC_SIM_ROS_NAMESPACE': '/stale', 'XGC_SIM_VRPN_CONFIG': '/stale'}
            binary, argv, env = entry.compose(['--world', str(world), '--paused', 'true', '--gui', 'false',
                '--ros-data', 'true', '--gazebo-bin', '/usr/bin/true', '--vrpn-config', str(vrpn),
                '--plugin-dir', directory, '__name:=fixture', '__ns:=/fixture'], environment)
            self.assertEqual(argv, [binary, '-u', '-s', 'libxgc2_simple_lidar_cpu.so', '-s', 'libxgc2_simple_lidar.so', '-s', 'libgazebo_ros_paths_plugin.so', '-s',
                'libxgc2_simulation_ros_data.so', '-s',
                'libgazebo_sim_vrpn_system_plugin.so', str(world)])
            self.assertEqual(env['XGC_SIM_VRPN_CONFIG'], str(vrpn))
            self.assertEqual(env['XGC_SIM_ROS_NAMESPACE'], '/fixture')
            self.assertEqual(env['GAZEBO_PLUGIN_PATH'], directory)
            self.assertEqual(environment['XGC_SIM_VRPN_CONFIG'], '/stale')
            _, argv, env = entry.compose(['--world', str(world), '--paused', 'false', '--gui', 'false',
                '--ros-data', 'false', '--gazebo-bin', '/usr/bin/true'], environment)
            self.assertEqual(argv, [binary, '-s', 'libxgc2_simple_lidar_cpu.so', '-s', 'libxgc2_simple_lidar.so', str(world)])
            self.assertNotIn('XGC_SIM_VRPN_CONFIG', env)
            self.assertNotIn('XGC_SIM_ROS_NAMESPACE', env)

    def test_unprepared_world_and_implicit_or_unknown_controls_fail(self):
        with tempfile.TemporaryDirectory() as directory:
            world = Path(directory)/'world.sdf'; world.write_text('<sdf><world name="bare"/></sdf>')
            args = ['--world', str(world), '--paused', 'false', '--gui', 'false', '--ros-data', 'false', '--gazebo-bin', '/usr/bin/true']
            with self.assertRaises(ValueError): entry.compose(args, {})
            world.write_text(WORLD)
            for extra in [['--probe'], ['__master:=http://station:11311'], ['__name:=one', '__name:=two'], ['--vrpn-config', 'relative.yaml']]:
                with self.subTest(extra=extra), self.assertRaises(ValueError): entry.compose(args+extra, {})

    def test_tracker_ports_override_is_explicit_and_strict(self):
        with tempfile.TemporaryDirectory() as directory:
            world = Path(directory)/'world.sdf'; world.write_text(WORLD)
            config = Path(directory)/'source.yaml'; config.write_text('port: 3884\ntracker_ports: {existing: 41000}\n')
            base = ['--world', str(world), '--paused', 'false', '--gui', 'false', '--ros-data', 'true',
                    '--gazebo-bin', '/usr/bin/true', '--vrpn-config', str(config)]
            _, _, env = entry.compose(base, {})
            self.assertEqual(env['XGC_SIM_VRPN_CONFIG'], str(config))
            _, _, env = entry.compose(base + ['--vrpn-tracker-ports', '{"uav1":41001,"uav2":41002}'], {})
            prepared = yaml.safe_load(Path(env['XGC_SIM_VRPN_CONFIG']).read_text())
            self.assertEqual(prepared['tracker_ports'], {'uav1': 41001, 'uav2': 41002})
            self.assertEqual(prepared['port'], 3884)
            _, _, env = entry.compose(base + ['--vrpn-tracker-ports', '{}'], {})
            self.assertEqual(yaml.safe_load(Path(env['XGC_SIM_VRPN_CONFIG']).read_text())['tracker_ports'], {})
            self.assertEqual(yaml.safe_load(config.read_text())['tracker_ports'], {'existing':41000})
            for raw in ('[]', '{"uav1":true}', '{"uav1":0}', '{"uav1":65536}', '{"uav1":1,"uav2":1}',
                        '{"uav1":1,"uav1":2}', '{"/uav1":1}', '{broken'):
                with self.subTest(raw=raw), self.assertRaises(ValueError):
                    entry.compose(base + ['--vrpn-tracker-ports', raw], {})
            with self.assertRaises(ValueError):
                entry.compose([*base[:-2], '--vrpn-tracker-ports', '{"uav1":41001}'], {})

    def test_gazebo_process_definitions_pass_the_json_map_as_one_argument(self):
        root = Path(__file__).resolve().parents[2] / 'process-definitions'
        for filename in ('gazebo-server.json', 'gazebo-server-hybrid.json'):
            definition = json.loads((root / filename).read_text())['definitions'][0]
            parameter = definition['parameters']['properties']['vrpnTrackerPorts']
            self.assertEqual(definition['parameters']['properties']['rosLogDir']['default'], '')
            self.assertEqual(parameter['type'], 'json')
            self.assertEqual(parameter['default'], '')
            args = definition['command']['args']; index = args.index('--vrpn-tracker-ports')
            self.assertEqual(args[index+1], '${vrpnTrackerPorts}')

            parameter = definition['parameters']['properties']['vrpnModelTrackers']
            self.assertEqual((parameter['type'], parameter['default']), ('json', ''))
            self.assertNotIn('vrpnModelTrackers', definition['parameters']['required'])
            self.assertEqual(args.count('--vrpn-model-trackers'), 1)
            self.assertEqual(args[args.index('--vrpn-model-trackers')+1], '${vrpnModelTrackers}')

    def prepared(self, data='port: 3884\n'):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        world = Path(directory.name)/'world.sdf'
        world.write_text(WORLD)
        source = world.parent/'authored.yaml'
        source.write_text(data)
        args = ['--world', str(world), '--paused', 'false', '--gui', 'false', '--ros-data', 'true',
                '--gazebo-bin', '/usr/bin/true', '--vrpn-config', str(source)]
        return source, args

    def test_frozen_bindings_override_all_discovery_without_changing_measurements(self):
        original = {
            'bind_address': '127.0.0.1', 'port': 3883, 'publish_rate': 120.0, 'scan_interval': 2.0,
            'mocap_noise': {'enabled': True, 'seed': 17, 'position_stddev_xyz': [1e-7, 1e-7, 1e-7]},
            'delay': {'enabled': True, 'timestamp_policy': 'sample_time', 'trackers': {'body7': {'base_ms': 4}}},
            'default_body_to_tracker': {'xyz': [0, 0, 0], 'rpy': [0, 0, 0]},
            'extrinsics': {'body7': {'translation': [1, 2, 3]}},
            'robots': {'body7': {'enabled': True, 'gazebo_model_name': 'slot-2', 'body_to_tracker': {'xyz': [0, 0, 3]}}},
            'manual_mapping': {'slot-2': 'body7'}, 'trackers': ['ugv'], 'enabled_trackers': ['uav'],
            'auto_mapping': {'enabled': True, 'include_patterns': ['.*']}, 'auto_track_known_models': True,
        }
        source, args = self.prepared(yaml.safe_dump(original))
        before = source.read_bytes()
        frozen = {'slot-2': 'body7', 'experiment:scout.01': 'another_name'}
        ports = {'body7': 40001, 'another_name': 40002}
        _, argv, env = entry.compose(args + ['--vrpn-model-trackers', json.dumps(frozen),
            '--vrpn-tracker-ports', json.dumps(ports), '--vrpn-auto-track-known-models', 'true',
            '--vrpn-tracker-patterns', 'uav,ugv,mecanum', '--vrpn-port', '3884'], {})
        self.assertIn('libgazebo_sim_vrpn_system_plugin.so', argv)
        result = Path(env['XGC_SIM_VRPN_CONFIG'])
        self.assertNotEqual(result, source)
        self.assertEqual(source.read_bytes(), before)
        self.assertEqual((source.parent/'world.sdf').read_text(), WORLD)
        expected = dict(original, manual_mapping=frozen, tracker_ports=ports, port=3884, trackers=[],
                        enabled_trackers=[], auto_mapping={'enabled': False, 'include_patterns': []},
                        auto_track_known_models=False)
        self.assertEqual(yaml.safe_load(result.read_bytes()), expected)

    def test_identifiers_remain_strings_in_the_native_yaml_reader(self):
        _, args = self.prepared('robots: {true: {enabled: true}, 42: {enabled: true}}\n'
                                'manual_mapping: {enabled: yes}\nvelocity_filter_cutoff: 3e1\n')
        mapping = {'true': '42', '42': 'true', '01': '1e9', 'yes': 'null', 'enabled': 'yes',
                   'A' * 256: 'é' * 128, 'sim:01': 'rigid/body-a'}
        _, _, env = entry.compose(args + ['--vrpn-model-trackers', json.dumps(mapping)], {})
        data = Path(env['XGC_SIM_VRPN_CONFIG']).read_text()
        self.assertEqual(yaml.safe_load(data)['manual_mapping'], mapping)
        self.assertEqual(yaml.safe_load(data)['velocity_filter_cutoff'], 30.0)
        self.assertEqual(set(yaml.safe_load(data)['robots']), {'true', '42'})
        # yaml-cpp infers numbers from plain exponent notation even when PyYAML does not.
        node = dict((k.value, v) for k, v in yaml.compose(data).value)['manual_mapping']
        self.assertTrue(all(key.style == value.style == '"' for key, value in node.value))

    def test_invalid_frozen_bindings_fail_before_publication(self):
        source, args = self.prepared()
        option = '--vrpn-model-trackers'
        invalid = ['[1]', 'null', '"{}"', ' ', '{', '{"slot":"one","slot":"two"}',
                   '{"a":"one","b":"one"}', json.dumps({str(n): 't'+str(n) for n in range(129)}),
                   ' '*65535+'{}', json.dumps({'x' * 256+str(n): 'a' for n in range(2)})]
        invalid += [json.dumps({key: 'body'}) for key in ('', 'a/b', 'a\n', 'a b', 'm' * 257, 'é')]
        invalid += [json.dumps({'slot': name}) for name in
                    ('', 0, False, [], {}, None, '/a', 'a/', ' a', 'a ', 'a\tb', 'a\x00', 'a\x7f',
                     'a\u0085', 'a\u2028', '\ud800', 'é' * 129, 'x' * 257)]
        for raw in invalid:
            with self.subTest(value=raw[:64]), self.assertRaises(ValueError):
                entry.compose(args + [option, raw], {})
        with self.assertRaises(ValueError):
            entry.compose(args + [option, '{"a":"body"}', option, '{}'], {})
        self.assertFalse((source.parent/'native-vrpn.yaml').exists())

    def test_mapping_bounds_match_native_bridge(self):
        source, args = self.prepared()
        at_limit = {str(i): 'body'+str(i) for i in range(128)}
        _, _, env = entry.compose(args + ['--vrpn-model-trackers', json.dumps(at_limit)], {})
        result = Path(env['XGC_SIM_VRPN_CONFIG'])
        before = result.read_bytes()
        self.assertEqual(yaml.safe_load(before)['manual_mapping'], at_limit)
        # Input fits in one argument but quoted native YAML would exceed 64 KiB.
        too_big = {str(i).zfill(251): 'a'*252+str(i) for i in range(128)}
        raw = json.dumps(too_big, separators=(',', ':'))
        self.assertLessEqual(len(raw), 65536)
        with self.assertRaisesRegex(ValueError, 'Prepared VRPN'):
            entry.compose(args + ['--vrpn-model-trackers', raw], {})
        self.assertEqual(result.read_bytes(), before)

    def test_native_yaml_limits_are_checked_before_publishing(self):
        source, args = self.prepared()
        for data in ('port: 1\\n' + '#' * 65536, 'robots: &cycle {body: *cycle}',
                     'delay: ' + '['*15 + '1' + ']'*15,
                     'mocap_noise: {seed: 2147483648}', 'publish_rate: .inf',
                     'delay: ' + json.dumps([0]*257), 'delay: ' + json.dumps([[0]*240]*18)):
            source.write_text(data)
            with self.subTest(config=data[:35]), self.assertRaises(ValueError):
                entry.compose(args + ['--vrpn-model-trackers', '{"slot":"body"}'], {})
        self.assertFalse((source.parent/'native-vrpn.yaml').exists())

    def test_conflicting_authored_identity_or_listener_is_rejected(self):
        source, args = self.prepared()
        frozen = ['--vrpn-model-trackers', '{"slot":"body"}']
        for text in ('manual_mapping: {slot: other}', 'manual_mapping: {other: body}', 'manual_mapping: []',
                     'manual_mapping: {}\nmanual_mapping: {}', 'robots: {body: {enabled: false}}',
                     'robots: {body: {gazebo_model_name: other}}', 'robots: {other: {gazebo_model: slot}}',
                     'robots: {body: {gazebo_model: slot, gazebo_model_name: other}}',
                     'robots: {body: {enabled: true, enabled: false}}', 'tracker_ports: {extra: 43001}',
                     'tracker_ports: {body: 3883}', 'tracker_ports: {body: 65536}'):
            source.write_text(text)
            with self.subTest(config=text), self.assertRaises(ValueError):
                entry.compose(args + frozen, {})
            self.assertEqual(source.read_text(), text)
        source.write_text('port: 3884\n')
        with self.assertRaises(ValueError):
            entry.compose(args + frozen + ['--vrpn-tracker-ports', '{"body":3884}'], {})
        same = source.with_name('native-vrpn.yaml')
        source.rename(same)
        with self.assertRaises(ValueError):
            entry.compose([*args[:-1], str(same)] + frozen, {})
        self.assertEqual(same.read_text(), 'port: 3884\n')

    def test_empty_bindings_preserve_standalone_and_non_vrpn_launch(self):
        source, args = self.prepared('manual_mapping: {old: old}\nauto_track_known_models: true\n')
        for option in ([], ['--vrpn-model-trackers', ''], ['--vrpn-model-trackers', '{}']):
            _, _, env = entry.compose(args + option, {})
            self.assertEqual(env['XGC_SIM_VRPN_CONFIG'], str(source))
            _, _, env = entry.compose(args + option + ['--vrpn-port', '3886'], {})
            self.assertEqual(yaml.safe_load(Path(env['XGC_SIM_VRPN_CONFIG']).read_text()),
                             {'manual_mapping': {'old': 'old'}, 'auto_track_known_models': True, 'port': 3886})
            _, argv, env = entry.compose(args[:-2] + option, {})
            self.assertNotIn('XGC_SIM_VRPN_CONFIG', env)
            self.assertNotIn('libgazebo_sim_vrpn_system_plugin.so', argv)
        with self.assertRaises(ValueError):
            entry.compose(args[:-2] + ['--vrpn-model-trackers', '{"slot":"body"}'], {})

    def test_allocated_socket_overrides_only_the_native_endpoint(self):
        with tempfile.TemporaryDirectory() as directory:
            world = Path(directory)/'world.sdf'; world.write_text(WORLD)
            socket_path = str(Path(directory)/'allocated.sock')
            args = ['--world', str(world), '--paused', 'false', '--gui', 'false',
                    '--ros-data', 'false', '--gazebo-bin', '/usr/bin/true']
            environment = {'XGC_SIM_SOCKET_PATH': '/stale.sock'}
            _, argv, env = entry.compose(args+['--socket-path', socket_path], environment)
            self.assertEqual(env['XGC_SIM_SOCKET_PATH'], socket_path)
            self.assertEqual(argv[-1], str(world))
            self.assertEqual(world.read_text(), WORLD)
            self.assertEqual(environment['XGC_SIM_SOCKET_PATH'], '/stale.sock')
            _, _, env = entry.compose(args, environment)
            self.assertNotIn('XGC_SIM_SOCKET_PATH', env)
            for invalid in ('', 'relative.sock', '/', '//private/world.sock',
                            '/private/../world.sock', '/'+('a'*107), '/private/\x00.sock'):
                with self.subTest(socket_path=invalid), self.assertRaises(ValueError):
                    entry.compose(args+['--socket-path', invalid], environment)

    def test_local_world_pins_ignition_without_repurposing_ros_interface(self):
        with tempfile.TemporaryDirectory() as directory:
            world = Path(directory)/'world.sdf'; world.write_text(WORLD)
            original = {'GAZEBO_MASTER_URI': 'http://127.0.0.1:11345',
                        'IGN_IP': '172.18.0.1', 'IGN_PARTITION': 'selected',
                        'IGN_RELAY': 'selected-relay', 'ROS_IP': '192.0.2.4'}
            args = ['--world', str(world), '--paused', 'false', '--gui', 'false',
                    '--ros-data', 'false', '--gazebo-bin', '/usr/bin/true']
            _, _, env = entry.compose(args, original)
            self.assertEqual(env['IGN_IP'], '127.0.0.1')
            for key in ('GAZEBO_MASTER_URI', 'IGN_PARTITION', 'IGN_RELAY', 'ROS_IP'):
                self.assertEqual(env[key], original[key])
            self.assertEqual(original['IGN_IP'], '172.18.0.1')

if __name__ == '__main__': unittest.main()
