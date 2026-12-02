# MoonEdge

MoonBit 原生的边缘设备只读采集、数据标准化、校验、规则和可靠路由框架。
MQTT、Modbus TCP、Modbus RTU 与 CoAP 使用同一套事件模型。协议和网关使用
MoonBit，串口配置和字节读写使用少量原生代码。

## 从 Mooncakes 安装

在已有的 MoonBit 项目中添加 `0.1.0`，使用原生目标构建。

```text
moon add mik1e80/moonedge@0.1.0
```

[Mooncakes 包](https://mooncakes.io/docs/mik1e80/moonedge) ·
[接口与扩展](docs/api-reference.md)

## 快速开始

需要 MoonBit `1.0.0-rc1+3c0520448` 或兼容新版，以及 Native C 编译器。
Windows 可使用配置好 C++ 工具的 Visual Studio，Linux 可使用 GCC/Clang。
旧版 0.10.17 无法编译当前 MQTT 依赖。首次解析依赖需要联网。

```text
git clone https://github.com/mik1e80/moonedge.git
cd moonedge
moon update
moon run examples/mqtt_sensor --target native
moon run examples/modbus_sensor --target native
moon run examples/multi_protocol --target native
```

三个示例自动启动本机临时端口上的协议对端，不需要硬件或额外服务。
融合示例验证 MQTT 三条与 Modbus 三条数据经过转换、校验和规则后，
成功进入独立输出队列。示例对端仅用于验证报文交互，不是完整 Broker。
独立 Aedes Broker 兼容性验证命令见[测试证据](docs/verification.md)。

## 配置运行

可先用 `discover` 查看本地网络上主动广播服务的设备。命令需要指定本机
IPv4 接口和协议，只输出候选设备，供人工确认。[设备发现说明](docs/discovery.md)

```text
moon run cmd/moonedge --target native -- check-config examples/config/basic.json
moon run cmd/moonedge --target native -- run examples/config/basic.json
```

`check-config` 在连接设备前验证配置；`run` 启动采集。
标准输出用于事件，标准错误用于最终统计或脱敏错误分类。
配置 `duration_ms` 到期后关闭采集连接，并在 `drain_timeout_ms` 内排空输出队列。
排空期限默认 5 秒，超时后待处理和正在投递的事件计为丢弃。
默认运行 30 秒，最长单次 24 小时。Ctrl+C 会触发资源清理，取消过程中的
排队数据不保证投递。输出文件父目录应预先建立。

配置指南提供 MQTT、Modbus TCP、Modbus RTU 和 CoAP 的对接说明与样例。
[配置指南](docs/configuration.md)
MQTT 载荷是扁平 JSON 标量对象；设备时间未知时保持 `observed_ms=null`。
网关接收时间和序号使用 JSON 十进制字符串，避免跨语言整数精度损失。
MQTT 账号密码通过 `username_env`、`password_env` 引用环境变量。

## 已实现能力

- **多协议统一采集**。MQTT、Modbus TCP、Modbus RTU 和 CoAP 可在同一个网关运行，
  通过统一事件模型完成字段映射、校验、规则筛选和条件路由。
- **设备和输出故障隔离**。单个设备断线时，其他设备继续采集。各输出使用独立有界队列和
  有限重试，单个输出失败时，健康输出仍可继续投递。
- **离线缓存与回放**。JSON Lines 可将已接收记录保存到有界磁盘缓存，重启后可继续回放。
  `replay` 命令按记录顺序写入目标文件，无需启动采集任务。
  [离线回放示例](docs/offline.md)
- **本地设备发现**。使用 DNS-SD 列出主动广播的 MQTT、Modbus TCP 和 CoAP 服务。
  [设备发现说明](docs/discovery.md)
- MQTT 3.1.1 QoS0 订阅、心跳、重连重订阅、最大帧限制及提前到达的保留消息。
- Modbus TCP FC03/04 只读采集，事务/协议/单元标识、长度与异常响应校验。
- Modbus RTU FC03/04 串口只读采集，支持 CRC 校验、字段转换和 JSONL 输出。参见[串口配置指南](docs/modbus-rtu.md)。
- CoAP UDP GET 只读采集，支持 JSON 遥测。
- U16/I16/U32/I32/F32 寄存器映射、字序配置、非有限数值拒绝。
- 统一事件、质量状态、字段映射、类型转换、单位缩放、范围和时效校验。
- 比较、逻辑组合、字段投影、多目标条件路由。
- 控制台、JSON Lines、自定义 Adapter/Processor/Sink 和运行统计。

## 验证与边界

```text
moon run tools/check-key.mbtx
moon run benchmarks/pipeline --target native --release
```

仅运行关键部分的必要测试，不运行全量测试。
已验证双协议 JSONL 输出、真实独立 MQTT Broker、100 设备并发、断线重连、
输出失败隔离、期限退出和畸形报文。实际命令、结果及未测项目见
[verification.md](docs/verification.md)。

首版不提供 TLS、MQTT QoS1/2 接入、设备写控制、数据库、
Broker 或 Exactly-once 保证。溢出/重试耗尽可能丢数据，输出重试可能重复。
真实设备验证和长时间资源观测列为后续交付项。[交付追踪](docs/delivery-tracker.md)

[架构](docs/architecture.md) · [配置](docs/configuration.md) ·
[接口与扩展](docs/api-reference.md) · [交付追踪](docs/delivery-tracker.md) ·
[项目申报书](docs/proposal.md)。开源许可证 Apache-2.0。
