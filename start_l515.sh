#!/bin/bash
cd /home/gqma/Projects/RealSense

# 检查镜像是否存在，如果不存在则构建
if ! docker images | grep -q realsense-l515-ros2; then
    echo "Building Docker image..."
    docker build -t realsense-l515-ros2:latest .
fi

# 运行容器
docker run -it --rm --privileged \
    --name realsense-l515 \
    --device=/dev/video0 \
    --device=/dev/video1 \
    --device=/dev/video2 \
    -v /dev/bus/usb:/dev/bus/usb \
    -v /tmp/.X11-unix:/tmp/.X11-unix \
    -e DISPLAY=${DISPLAY:-:0} \
    -e ROS_DOMAIN_ID=0 \
    --network host \
    realsense-l515-ros2:latest
