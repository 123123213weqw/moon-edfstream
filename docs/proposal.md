# MoonEdfStream 项目申报书

**申报版本 0.1.0 · GitHub 账号 123123213weqw · 核心语言 MoonBit · Apache-2.0**

生理信号采集、科研数据整理和事件标注工具需要交换 EDF/EDF+ 文件，同时保留各通道采样率、校准关系与记录间断。MoonEdfStream 提供可嵌入的 MoonBit 基础库，把 EDF、EDF+C、EDF+D 转成记录与事件模型，支持数字样本、物理量读取、记录和通道选择，以及标准文件重编码。

项目的技术重点是 EDF 的分组头字段、多采样率数据记录，以及 EDF+ 的 TAL 时间语义。时间用 `Int64` 纳秒表示，首记录的小数秒起点、数据间断和 UTF-8 注释进入同一模型。裁剪会更新起始日期和时间、重定位 TAL，并保留原始整数样本、校准和选中记录中的注释列表。多个注释通道与不透明 reserved 信息也随文件保留。

公开验证使用固定来源和 SHA-256 的 PyEDFlib 合成波形 EDF，包含 600 条记录、11 个 200 Hz 信号和注释通道。独立参考 `edfio 0.4.18` 对照 1,320,000 个数字样本，逐值一致，物理量最大绝对误差约 `1.57 × 10⁻¹³`。重编码后由 edfio 再次读取，结果相同。另有 12 个由 edfio 写出的不同采样率 EDF+ 文件，完成 MoonBit 导入、JSON 交换、重编码和参考重读。EDF+D 的纳秒起点与记录选择另外核验二进制 TAL。

本地 JavaScript、Wasm、Wasm GC 各通过 12 组测试，覆盖日期跨年、间断、精确时间、UTF-8、非法容量、输入截断和返回值隔离。四后端 CI 配置包含 Linux Native 的实际执行，验收状态以对应提交的运行记录为准。

```sh
moon add 123123213weqw/moon_edfstream@0.1.0
moon run cmd/main --target js -- write examples/gapped-signals.json _build/gapped.edf
moon run cmd/main --target js -- clip _build/gapped.edf _build/selected.edf 1 2 0
python scripts/verify.py
```

库处理 16 位 EDF/EDF+、每通道独立采样率和校准，文件上限 64 MB、信号上限 256，时间精度为最多 9 位小数。日期处理采用 EDF 1985–2084 窗口。它用于信号文件整理和互操作，临床解释由下游应用负责。命令行通过 Node.js 读写文件，格式与时间语义由 MoonBit 实现。

[GitHub](https://github.com/123123213weqw/moon-edfstream) · [MoonCakes](https://mooncakes.io/docs/123123213weqw/moon_edfstream@0.1.0) · [完整材料](proposal-full.md) · [验证脚本](../scripts/verify.py) · [数据来源](../fixtures/provenance.json)
