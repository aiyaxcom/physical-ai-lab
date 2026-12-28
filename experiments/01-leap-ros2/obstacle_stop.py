#!/usr/bin/env python3
import math
import rclpy
from rclpy.node import Node
from rclpy.qos import QoSProfile, ReliabilityPolicy
from sensor_msgs.msg import LaserScan
from geometry_msgs.msg import Twist


class ObstacleStop(Node):
    def __init__(self):
        super().__init__('obstacle_stop')

        # /scan 发布者使用 BEST_EFFORT，订阅端必须匹配
        scan_qos = QoSProfile(depth=10, reliability=ReliabilityPolicy.BEST_EFFORT)
        self.sub = self.create_subscription(LaserScan, '/scan', self.scan_cb, scan_qos)

        # /cmd_vel 发布者
        self.pub = self.create_publisher(Twist, '/cmd_vel', 10)

        # 参数
        self.stop_distance = 0.30      # 前方 30cm 内有障碍则触发
        self.front_angle_deg = 30.0    # 只看正前方 ±30°
        self.back_speed = -0.10        # 后退速度 m/s
        self.back_duration = 0.5       # 后退持续时间 s
        self.back_until = 0.0

        self.timer = self.create_timer(0.1, self.timer_cb)
        self.get_logger().info('obstacle_stop started')

    def scan_cb(self, msg):
        front_ranges = []
        for i, r in enumerate(msg.ranges):
            if not math.isfinite(r) or r < msg.range_min or r > msg.range_max:
                continue
            angle = msg.angle_min + i * msg.angle_increment
            if abs(angle) <= math.radians(self.front_angle_deg):
                front_ranges.append(r)

        if not front_ranges:
            return

        min_dist = min(front_ranges)
        if min_dist < self.stop_distance:
            self.get_logger().warn(f'Obstacle at {min_dist:.2f} m, stopping/backing')
            self.back_until = self.get_clock().now().nanoseconds / 1e9 + self.back_duration

    def timer_cb(self):
        now = self.get_clock().now().nanoseconds / 1e9
        cmd = Twist()
        if now < self.back_until:
            cmd.linear.x = self.back_speed
        else:
            cmd.linear.x = 0.0
        cmd.angular.z = 0.0
        self.pub.publish(cmd)


def main():
    rclpy.init()
    node = ObstacleStop()
    try:
        rclpy.spin(node)
    except KeyboardInterrupt:
        pass
    finally:
        stop = Twist()
        if hasattr(node, 'pub'):
            node.pub.publish(stop)
        node.destroy_node()
        rclpy.shutdown()


if __name__ == '__main__':
    main()
