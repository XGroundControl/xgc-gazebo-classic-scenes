# square_static

This world defines 0 SDF includes and 1 inline models.

[World file](square_static.world)

![square static](preview.png)

```bash
roslaunch gazebo_ros empty_world.launch world_name:="$(rospack find gazebo_sim_worlds)/worlds/square_static/square_static.world" gui:=false paused:=true
```
