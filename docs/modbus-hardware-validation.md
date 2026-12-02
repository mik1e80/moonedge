# Modbus TCP 与 RTU 实物验证

先分别验证 TCP 和 RTU 的读数，再将两台设备接到同一个网关，验证一台断线时另一台仍能采集。本流程使用 FC03 或 FC04，每个设备先读一个寄存器。

## 接线前确认

| 项目 | 需要提供的信息 |
| --- | --- |
| 两台设备 | 型号、固件版本、单元地址、可读取的寄存器及功能码、数据类型、缩放和单位。挑选可从设备屏幕或厂商工具核对的读数。 |
| TCP | 测试设备 IP、Modbus 端口、网关所在电脑能否访问测试网段。 |
| RTU | Windows 的 `COMx` 或 Linux 的 `/dev/ttyUSBx`、波特率、校验位、停止位。用支持自动收发切换的 RS-485 转接器，按设备手册接线，并确认串口可打开且未被其他进程占用。 |

使用允许短时断开的测试环境。获取参考读数后，先关闭任何会同时占用同一串口的工具。恢复试验可优先断开测试 TCP 设备的网络连接，让 RTU 继续采集。

## 复制并填写配置

| 模板 | 用途 |
| --- | --- |
| [modbus_tcp.json](../examples/config/hardware/modbus_tcp.json) | TCP 独立运行，最多 5 条事件 |
| [modbus_rtu.json](../examples/config/hardware/modbus_rtu.json) | RTU 独立运行，最多 5 条事件 |
| [modbus_recovery.json](../examples/config/hardware/modbus_recovery.json) | 两台设备同时运行 60 秒，用于断线和恢复 |

以下 PowerShell 命令从仓库根目录执行。Linux 上可用 `mkdir -p` 和 `cp` 创建同样的目录并复制模板，其余 `moon` 命令相同。

```powershell
New-Item -ItemType Directory -Force out/hardware-validation | Out-Null
Copy-Item examples/config/hardware/*.json out/hardware-validation/
```

只编辑 `out/hardware-validation/` 下的副本。把模板中的 `192.0.2.10` 和 `COM999`
替换为实际地址和串口。填好 `unit` 和 `function`（3 为保持寄存器，4 为输入寄存器），
并按手册填写零基 `address`。例如，若手册使用传统的 40001 编号，对应的线地址通常是 0。
模板默认将单个寄存器输出为无符号 `raw_register`。如选择两寄存器值，按手册同时调整
`count`、`fields[].type` 和字序。需要在网关内转换工程值时，可加配置映射。
[配置说明](configuration.md) · [RTU 串口设置](modbus-rtu.md)

```powershell
moon run cmd/moonedge --target native -- check-config out/hardware-validation/modbus_tcp.json
moon run cmd/moonedge --target native -- check-config out/hardware-validation/modbus_rtu.json
```

两条命令应返回 `"valid":true`、一个设备和一个输出。配置通过后分别运行采集。
JSON Lines 文件采用追加模式，每次重试前请改用新文件名或存档之前的结果。

```powershell
moon run cmd/moonedge --target native -- run out/hardware-validation/modbus_tcp.json 2> out/hardware-validation/tcp.report.log
moon run cmd/moonedge --target native -- run out/hardware-validation/modbus_rtu.json 2> out/hardware-validation/rtu.report.log
```

单设备通过条件是对应 JSONL 中有 5 条事件，来源分别为 `modbus_tcp` 和 `modbus_rtu`，
报告中设备 `received` 和输出 `delivered` 均为 5，设备 `errors`、`rejected` 与输出
`failed`、`dropped` 均为 0。将读数与相近时刻的设备显示或厂商工具结果比对，注明原始值、
实际缩放、单位及合理误差。如果字段没有映射，则依据设备手册从 `raw_register` 换算。

## 双设备断线与恢复

把已验证的两台设备配置分别复制到 `modbus_recovery.json` 的 `devices`，保留恢复模板的
运行时限和重试设置。校验结果应为两个设备和一个输出。

```powershell
moon run cmd/moonedge --target native -- check-config out/hardware-validation/modbus_recovery.json
moon run cmd/moonedge --target native -- run out/hardware-validation/modbus_recovery.json 2> out/hardware-validation/recovery.report.log
```

确认 `recovery.jsonl` 已出现两种来源后，断开一台测试设备约 5–10 秒，再在 60 秒运行期限内
恢复连接。记录两次操作的时间。确认另一台在断开期间仍持续产出，断开的设备在恢复后重新
产出。用 `received_ms` 和 `device_id` 对照时间线，核对被断开设备有错误计数、健康设备无
错误，输出无失败和丢弃。运行结束后保留最终统计。

## 保存验证结果

记录 MoonEdge 提交、工具链版本、主机系统、设备型号和固件、最终配置、预期值与实际值、
断开和恢复时间、代表性 JSONL 记录及最终统计。现场地址和设备标识可在分享前脱敏。
区分配置通过、单设备读数通过和双设备恢复通过三个结果。
