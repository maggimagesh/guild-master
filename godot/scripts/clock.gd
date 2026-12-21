class_name Clock
## Game time: advances by each frame's delta (main.gd). Pacing, camera holds, animation and transitions use this, so a
## Movie Maker render at a fixed 60 fps plays at the right speed however long each frame takes to encode.
## (Network retries, idle detection and the benchmark stay on wall time.)
static var t := 0.0
