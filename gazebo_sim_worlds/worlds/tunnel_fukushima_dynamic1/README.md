# tunnel_fukushima_dynamic1

This world includes moving obstacles. Load the matching scene plugins before starting the simulation.

[World file](tunnel_fukushima_dynamic1.world)

![tunnel fukushima dynamic1](preview.png)

```bash
roslaunch gazebo_ros empty_world.launch world_name:="$(rospack find gazebo_sim_worlds)/worlds/tunnel_fukushima_dynamic1/tunnel_fukushima_dynamic1.world" gui:=false paused:=true
```
