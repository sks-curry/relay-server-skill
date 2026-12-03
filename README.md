# relay-server-skill

自建 RustDesk ID 与中继服务器，提供 Docker Compose 部署配置、电脑和手机端设置，以及中继连接验证和排错指南。

在带公网 IPv4 地址的 Linux VPS 上运行 RustDesk Server OSS，从自己的电脑或手机连接已获授权的远程电脑。配置默认强制中继，方便确认远程桌面的流量走自建服务器。

`hbbs` 负责设备 ID 注册和连接协调。建立会话后，`hbbr` 在主控端和被控端之间转发数据。

## 1. 在 VPS 上启动服务

准备 Docker 和 Docker Compose v2。从项目目录执行：

```bash
cp .env.example .env
```

编辑 `.env`，把 `RUSTDESK_HOST` 改为 VPS 公网 IPv4 或解析到该地址的域名，填写主机名即可。默认使用 RustDesk Server OSS 1.1.16 和以下端口：

| 服务 | VPS 入站端口 | 用途 |
| --- | --- | --- |
| `hbbs` | 21115/TCP | NAT 类型检测 |
| `hbbs` | 21116/TCP、21116/UDP | 连接协调、ID 注册和心跳 |
| `hbbr` | 21117/TCP | 中继转发 |

在云安全组或上游防火墙允许主控端与被控端访问这些端口。Docker 在 Linux 上会配置转发规则，若要用主机防火墙限制来源，请使用对 Docker 发布端口生效的规则。模板仅发布表中端口，桌面及移动客户端使用此端口集合。

```bash
docker compose config --quiet
docker compose up -d
docker compose ps
docker compose exec -T hbbs cat /root/id_ed25519.pub
```

最后一条命令输出客户端要填写的服务器公钥。备份 `data/` 以保留服务器身份及数据，并将其中的 `id_ed25519` 私钥留在受控存储中。

## 2. 配置两端 RustDesk

在主控端和被控端都打开 **设置 → 网络 → ID/中继服务器**，填入同一套配置：

| 客户端字段 | 填写内容 |
| --- | --- |
| ID 服务器 | `relay.example.com:21116` |
| 中继服务器 | `relay.example.com:21117` |
| Key | `id_ed25519.pub` 的完整内容 |
| API 服务器 | 留空 |

把示例域名换成自己的 VPS 地址。然后在主控端输入被控端显示的 RustDesk ID，由被控端接受连接或使用其授权密码完成验证。服务器公钥用于校验服务器配置；远程控制仍需设备端授权。

## 3. 确认会话经过中继

在 VPS 上运行以下命令，然后从另一台设备发起一次新连接：

```bash
docker compose logs --follow --since 2m hbbs hbbr
```

`hbbs` 启动日志应显示 `ALWAYS_USE_RELAY=Y`。远程桌面成功打开后，在 `hbbr` 日志中找本次尝试对应的 `Relayrequest … got paired`。客户端若提供会话连接信息，也可核对连接类型为中继。

| 现象 | 优先检查 |
| --- | --- |
| 任何一端显示未就绪 | 两端的 ID 服务器、服务器公钥、云安全组中的 21116/TCP 和 21116/UDP。 |
| 设备已就绪，远程会话失败 | 客户端中继地址、`hbbr` 容器状态、21117/TCP 和被控端的会话授权。 |
| `hbbr` 提示 key 无效 | 核对两端 Key，检查 `hbbs` 与 `hbbr` 是否挂载同一数据目录。 |

## 4. 调整端口或允许直连

- 改端口时，在 `.env` 中设置三个不同的主机端口，`NAT_TEST_PORT` 填 `ID_PORT - 1`。同步更新防火墙和两个客户端的 ID、中继地址，再运行 `docker compose up -d` 让配置生效。容器内部端口保留默认值。
- 想先尝试点对点连接、失败时再使用中继，可把 `ALWAYS_USE_RELAY` 改为 `N` 后重新运行 `docker compose up -d`。
- 停止服务用 `docker compose down`。需要连同运行数据备份时，先停止服务，再备份 `data/`。

## 原包与 systemd 部署

上传的三个文件保留在 [original-skill/](original-skill/)。如果已有 systemd 部署，按 [原始说明](original-skill/SKILL.md) 核对服务名和数据目录。包内 `change-ports.sh` 依赖两份现有 systemd drop-in、指定的 nftables 文件及配套服务，且只抽查 TCP 监听。复用这套部署时还要单独验证 UDP 注册和两个客户端的实际连接。

参考 [RustDesk OSS 安装文档](https://rustdesk.com/docs/en/self-host/rustdesk-server-oss/install/)、[Docker 文档](https://rustdesk.com/docs/en/self-host/rustdesk-server-oss/docker/)、[客户端设置](https://rustdesk.com/docs/en/client/) 和 [RustDesk Server Releases](https://github.com/rustdesk/rustdesk-server/releases)。
