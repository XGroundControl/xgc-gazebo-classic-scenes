# scene_editable

Start the scene adapter, then use `/xgc/scene/gazebo/apply` to add obstacles. Clearing the scene leaves the robots, cameras and ground intact.

[World file](scene_editable.world)

```bash
roslaunch gazebo_ros empty_world.launch world_name:="$(rospack find gazebo_sim_worlds)/worlds/scene_editable/scene_editable.world" gui:=false paused:=true
```
