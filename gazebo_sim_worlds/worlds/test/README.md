# test

This world defines 0 SDF includes and 2 inline models.

[World file](test.world)

![test](preview.png)

```bash
roslaunch gazebo_ros empty_world.launch world_name:="$(rospack find gazebo_sim_worlds)/worlds/test/test.world" gui:=false paused:=true
```
