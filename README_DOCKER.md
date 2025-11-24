# RealSense L515 ROS2 Docker 环境

由于L515相机对驱动的兼容性比较特殊，默认的realsense-ros安装过程无法使用。因此本仓库提供一种生成L515 ROS2 Topic的方式，并封装为Docker以供使用。

这个 Dockerfile 用于创建支持 Intel RealSense L515 深度相机的 ROS2 Foxy 环境。

## 版本信息

- **基础镜像**: Ubuntu 20.04
- **ROS2 版本**: Foxy Fitzroy
- **librealsense SDK**: 2.54.1 (L515 支持的最后版本)
- **realsense-ros**: ros2-master 分支


## 创建联网隧道

```bash
ssh -N -L 0.0.0.0:18889:127.0.0.1:8889 localhost
```

## 构建 Docker 镜像

### 方法: 使用本地 realsense-ros 目录

```bash
cd /home/gqma/Projects/RealSense
docker build -t realsense-l515-ros2:latest . 
```


## 运行容器

### 基本运行

```bash
docker run -it --rm \
    --device=/dev/video0 \
    --privileged \
    realsense-l515-ros2:latest
```

### 完整运行（推荐，包含所有必要的设备访问）

```bash
docker run -it --rm \
    --device=/dev/video0 \
    --device=/dev/video1 \
    --device=/dev/video2 \
    --privileged \
    -v /dev/bus/usb:/dev/bus/usb \
    -e DISPLAY=$DISPLAY \
    -v /tmp/.X11-unix:/tmp/.X11-unix \
    realsense-l515-ros2:latest
```

### 使用 docker-compose（推荐）

创建 `docker-compose.yml` 文件：

```yaml
version: '3.8'

services:
  realsense:
    build: .
    image: realsense-l515-ros2:latest
    container_name: realsense-l515
    privileged: true
    devices:
      - /dev/video0:/dev/video0
      - /dev/video1:/dev/video1
      - /dev/video2:/dev/video2
    volumes:
      - /dev/bus/usb:/dev/bus/usb
      - ./realsense-ros:/opt/ros_ws/src/realsense-ros
    environment:
      - DISPLAY=${DISPLAY}
      - ROS_DOMAIN_ID=0
    volumes:
      - /tmp/.X11-unix:/tmp/.X11-unix
    network_mode: host
```

然后运行：

```bash
docker compose up -d
docker compose exec realsense bash
```



## 测试相机

在容器内运行以下命令测试相机：

```bash
# 启动 realsense 节点
ros2 launch realsense2_camera rs_launch.py

# 或者使用自定义配置
ros2 launch realsense2_camera rs_launch.py \
    camera_name:=camera \
    enable_depth:=true \
    enable_color:=true \
    enable_infra1:=false \
    enable_infra2:=false
```

## 查看话题

```bash
# 列出所有话题
ros2 topic list

# 查看深度图像
ros2 topic echo /camera/depth/image_rect_raw

# 查看彩色图像
ros2 topic echo /camera/color/image_raw
```


## Rviz可视化

由于docker的rootless模式network host并不能真正起作用。即无法直接向宿主机127.0.0.1发送数据。因此需要做一层转发
ssh -X -N -L 0.0.0.0:6809:127.0.0.1:6808 localhost

####  查看日志
docker compose logs -f rviz
docker compose exec rviz bash


####  显示图像

设置参考坐标系 (Fixed Frame)
左上角 Global Options -> Fixed Frame
map 改为 camera_link 可手动输入

添加 Image 插件
左下角的 Add 按钮
向下滚动找到 Image，点击选中它。

选择要订阅的话题 (Topic)
左侧 Displays 面板中，你会看到新增加了一个 Image 项。
找到 Topic 这一行
选择或输入：/camera/color/image_raw

####  (进阶)显示点云

realsense容器要运行
ros2 launch realsense2_camera rs_launch.py \
    enable_pointcloud:=true \
    align_depth.enable:=true \
    enable_sync:=true



## 注意事项

1. **USB 设备访问**: 容器需要 `--privileged` 标志或适当的设备映射来访问 USB 设备。

2. **librealsense 版本**: 使用 2.54.1 版本是因为从 2.55.1 开始，Intel 停止了对 L515 的支持。

3. **RSUSB 后端**: Dockerfile 使用 `FORCE_RSUSB_BACKEND=true` 构建 librealsense，这样可以避免对内核模块的依赖，更适合 Docker 环境。

4. **ROS2 版本**: Ubuntu 20.04 对应 ROS2 Foxy，这是官方推荐的组合。

5. **权限问题**: 如果遇到权限问题，可以在容器内运行：
   ```bash
   sudo chmod 666 /dev/video*
   ```

## 故障排除

### 相机无法检测

1. 检查 USB 连接：
   ```bash
   lsusb | grep Intel
   ```

2. 检查设备节点：
   ```bash
   ls -l /dev/video*
   ```

3. 检查 udev 规则：
   ```bash
   udevadm control --reload-rules
   udevadm trigger
   ```

### 编译错误

如果遇到编译错误，可以尝试：

1. 清理构建缓存：
   ```bash
   docker build --no-cache -t realsense-l515-ros2:latest .
   ```

2. 检查依赖：
   ```bash
   rosdep install --from-paths src --ignore-src -r -y
   ```

## 参考链接

- [realsense-ros GitHub](https://github.com/IntelRealSense/realsense-ros)
- [librealsense GitHub](https://github.com/IntelRealSense/librealsense)
- [ROS2 Foxy 文档](https://docs.ros.org/en/foxy/)

