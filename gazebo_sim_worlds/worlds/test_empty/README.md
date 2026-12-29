# test_empty

This world defines 0 SDF includes and 1 inline models.

[World file](test_empty.world)

![test empty](preview.png)

```bash
roslaunch gazebo_ros empty_world.launch world_name:="$(rospack find gazebo_sim_worlds)/worlds/test_empty/test_empty.world" gui:=false paused:=true
```
