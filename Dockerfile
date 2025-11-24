# Dockerfile for RealSense L515 with ROS2 Foxy
# Based on Ubuntu 20.04 with librealsense 2.54.1

FROM nvidia/cuda:12.8.0-cudnn-devel-ubuntu20.04

# 设置环境变量，避免交互式安装
ENV DEBIAN_FRONTEND=noninteractive
ENV TZ=Asia/Shanghai

# 设置 ROS2 环境变量
ENV ROS_DISTRO=foxy
ENV ROS_ROOT=/opt/ros/$ROS_DISTRO
ENV ROS_WS=/opt/ros_ws

# 18889
ENV http_proxy="http://10.5.20.132:18889" 
ENV https_proxy="http://10.5.20.132:18889"

# 同时保留大写版本以实现最佳兼容性
ENV HTTP_PROXY="http://10.5.20.132:18889"
ENV HTTPS_PROXY="http://10.5.20.132:18889"


RUN apt-get update

# 安装基础依赖
RUN apt-get install -y \
    curl \
    gnupg2 \
    lsb-release \
    ca-certificates \
    build-essential \
    cmake \
    git \
    wget \
    vim \
    sudo \
    udev \
    libssl-dev \
    libusb-1.0-0-dev \
    pkg-config \
    libgtk-3-dev \
    libglfw3-dev \
    libgl1-mesa-dev \
    libglu1-mesa-dev \
    python3 \
    python3-pip \
    python3-argcomplete \
    && rm -rf /var/lib/apt/lists/*

# 添加 ROS2 仓库
# 使用国内镜像源（清华镜像）以提高下载速度，如果代理可用也可以使用官方源
RUN curl -sSL https://raw.githubusercontent.com/ros/rosdistro/master/ros.key -o /usr/share/keyrings/ros-archive-keyring.gpg || \
    wget -O /usr/share/keyrings/ros-archive-keyring.gpg https://raw.githubusercontent.com/ros/rosdistro/master/ros.key && \
    # echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/ros-archive-keyring.gpg] https://mirrors.tuna.tsinghua.edu.cn/ros2/ubuntu $(lsb_release -cs) main" | tee /etc/apt/sources.list.d/ros2-latest.list > /dev/null
    echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/ros-archive-keyring.gpg] http://packages.ros.org/ros2/ubuntu $(. /etc/os-release && echo $UBUNTU_CODENAME) main" | sudo tee /etc/apt/sources.list.d/ros2.list > /dev/null
# 安装 ROS2 Foxy
RUN apt-get update 
RUN apt-get install -y \
    libeigen3-dev 
    

RUN apt-get install -y \
    python3-colcon-common-extensions \
    python3-rosdep \
    python3-vcstool \
    && rm -rf /var/lib/apt/lists/*
RUN apt-get update 
RUN apt-get -o Acquire::Retries=5 install -y --fix-missing\
    ros-foxy-desktop 
RUN apt-get install -y \    
    ros-foxy-image-transport \
    ros-foxy-cv-bridge \
    ros-foxy-diagnostic-updater \
    ros-foxy-tf2-ros \
    ros-foxy-tf2-geometry-msgs \
    ros-foxy-message-filters \
    ros-foxy-nav-msgs\
    && rm -rf /var/lib/apt/lists/*


# 初始化 rosdep
RUN rosdep init || true && \
    rosdep update

# 安装 librealsense 2.54.1 (L515 支持的最后版本)
# 使用 RSUSB 后端模式，避免内核模块依赖（适合 Docker 环境）
WORKDIR /opt
RUN git clone https://github.com/IntelRealSense/librealsense.git -b v2.54.1 && \
    cd librealsense && \
    mkdir build && \
    cd build && \
    cmake .. \
        -DCMAKE_BUILD_TYPE=Release \
        -DBUILD_EXAMPLES=false \
        -DBUILD_GRAPHICAL_EXAMPLES=false \
        -DBUILD_TOOLS=false \
        -DFORCE_RSUSB_BACKEND=true \
        -DBUILD_PYTHON_BINDINGS=true \
        -DPYTHON_EXECUTABLE=/usr/bin/python3 && \
    make -j$(nproc) && \
    make install && \
    ldconfig && \
    cd /opt && \
    rm -rf librealsense


# 配置 udev 规则（用于 USB 设备访问）
RUN echo 'SUBSYSTEM=="usb", ATTRS{idVendor}=="8086", MODE="0666", GROUP="plugdev"' > /etc/udev/rules.d/99-realsense-libusb.rules && \
    echo 'KERNEL=="iio:device*", ATTRS{idVendor}=="8086", MODE="0666", GROUP="plugdev"' >> /etc/udev/rules.d/99-realsense-libusb.rules && \
    echo 'KERNEL=="video*", ATTRS{idVendor}=="8086", MODE="0666", GROUP="video"' >> /etc/udev/rules.d/99-realsense-libusb.rules

# 安装 realsense-ros (Option 1: 尝试使用 debian 包)
# 注意：Foxy 是 EOL 版本，可能不支持 debian 包，如果失败则回退到 Option 2
RUN apt-get update && \
    apt-get install -y \
        ros-foxy-xacro \
        ros-foxy-sensor-msgs \
        ros-foxy-rclcpp-components \
    && (apt-get install -y \
            ros-foxy-realsense2-camera \
            ros-foxy-realsense2-camera-msgs \
            ros-foxy-realsense2-description \
        2>&1 | tee /tmp/option1.log && echo "OPTION1_SUCCESS" > /tmp/install_method.txt || \
        (echo "OPTION2_FALLBACK" > /tmp/install_method.txt && echo "Option 1 failed, will use Option 2")) \
    && rm -rf /var/lib/apt/lists/*

# Option 2: 从源码安装（如果 Option 1 失败或需要自定义版本）
# 创建 ROS2 工作空间
WORKDIR $ROS_WS
RUN mkdir -p src

# 复制 realsense-ros 源码
COPY realsense-ros src/realsense-ros

# 修改 CMakeLists.txt 以支持 librealsense 2.54.1（L515 需要）
RUN sed -i 's/realsense2 2\.56/realsense2 2.54/g' src/realsense-ros/realsense2_camera/CMakeLists.txt && \
    sed -i 's/realsense2-gl 2\.56/realsense2-gl 2.54/g' src/realsense-ros/realsense2_camera/CMakeLists.txt || true

# 安装依赖并编译（仅在 debian 包不可用时）
RUN bash -c "if [ \"\$(cat /tmp/install_method.txt 2>/dev/null)\" != \"OPTION1_SUCCESS\" ]; then \
        echo 'Building from source (Option 2)...' && \
        export ROS_DISTRO=foxy && \
        source $ROS_ROOT/setup.bash && \
        cd $ROS_WS/src/realsense-ros && \
        rosdep update && \
        rosdep install --from-paths . --ignore-src -r -y || true && \
        cd $ROS_WS && \
        colcon build --merge-install --symlink-install --cmake-args -DCMAKE_BUILD_TYPE=Release; \
    else \
        echo 'Using debian packages (Option 1)'; \
    fi"
    
RUN apt-get update
RUN apt-get install -y \
        ros-foxy-console-bridge-vendor \
    && rm -rf /var/lib/apt/lists/*

# 创建符号链接以兼容 ROS2 Foxy 的 realsense2_camera（需要 2.51 版本）
# ROS2 Foxy 的 realsense2_camera 包链接到 librealsense2.so.2.51
RUN cd /usr/local/lib && \
    if [ -f librealsense2.so.2.54.1 ]; then \
        ln -sf librealsense2.so.2.54.1 librealsense2.so.2.51 && \
        ln -sf librealsense2.so.2.54.1 librealsense2.so.2.51.0 && \
        ldconfig; \
    fi


# 设置环境变量
ENV PATH=$ROS_ROOT/bin:$ROS_WS/install/bin:$PATH
# 添加 x86_64-linux-gnu 路径以修复 libconsole_bridge 找不到的问题
ENV LD_LIBRARY_PATH=$ROS_ROOT/lib/x86_64-linux-gnu:$ROS_ROOT/lib:$ROS_WS/install/lib:$LD_LIBRARY_PATH
ENV PYTHONPATH=$ROS_ROOT/lib/python3.8/site-packages:$ROS_WS/install/lib/python3.8/site-packages:$PYTHONPATH
ENV AMENT_PREFIX_PATH=$ROS_ROOT:$ROS_WS/install

# 创建启动脚本
# 检查工作空间的 setup.bash 是否存在（如果使用 debian 包可能不存在）
RUN echo '#!/bin/bash\n\
# Source ROS2 环境\n\
source /opt/ros/foxy/setup.bash\n\
if [ -f /opt/ros_ws/install/setup.bash ]; then\n\
    source /opt/ros_ws/install/setup.bash\n\
fi\n\
exec "$@"' > /entrypoint.sh && \
    chmod +x /entrypoint.sh

# 设置工作目录
WORKDIR $ROS_WS

# 设置入口点
ENTRYPOINT ["/entrypoint.sh"]

# 默认命令
CMD ["/bin/bash"]

