# 打卡闯关・主从账号打卡游戏

按《主从账号打卡游戏需求文档》落地的 H5 项目：主账号制定打卡规则与时段，从账号按关卡现场拍照打卡，未完成或验证不通过时进入关卡阻断，并下发**提示类**硬件动作（提示灯 / 蜂鸣 / 短时震动）。

> 关于硬件：协议与实现只支持提示类动作，服务端强制钳制强度、时长与频次，硬件侧要求内置上限、超时自动停止和物理急停。任何可能造成人身伤害的输出都不在本项目范围内。

## 技术栈



| 层       | 选型                                             |
| ------- | ---------------------------------------------- |
| 前端      | Vue 3 + Vite + vue-router，移动端 H5，Web Bluetooth |
| 后端      | Node.js 18+ / Express（ESM）                     |
| 数据库     | MySQL 8（账号、任务、关系、打卡、惩罚日志）                      |
| 缓存 / 队列 | Redis（会话 nonce 防重放、延时队列、站内通知）                  |
| 存储      | 本地 `uploads`（预留对象存储适配点）                        |

## 目录结构



```
d6/
├─ server/                     # 服务端
│  ├─ src/
│  │  ├─ app.js                # 入口：中间件、路由挂载、调度器启动
│  │  ├─ config.js             # 配置与安全边界常量
│  │  ├─ db.js                 # MySQL 连接池 + Redis + 事务封装
│  │  ├─ memory-redis.js       # 无 Redis 时的进程内实现（开发用）
│  │  ├─ middleware.js         # 鉴权、角色守卫、防重放、错误处理
│  │  ├─ utils.js              # JWT、HMAC、统一响应
│  │  ├─ routes/               # auth / bind / task / checkin / level / punish
│  │  ├─ services/             # level 状态机、punish 硬件联动、storage 存储
│  │  ├─ jobs/scheduler.js     # Redis 延时队列：开始提醒 + 超时判定
│  │  ├─ sql/schema.sql        # 建表语句
│  │  └─ db/migrate.js         # 建库建表 + 演示数据
│  └─ .env.example
├─ web/                        # 前端 H5
│  └─ src/
│     ├─ api.js                # 带签名的请求封装
│     ├─ store.js              # 登录态与提示
│     ├─ views/                # Login / MasterHome / TaskEdit / SlaveHome / Checkin / Device / BindApply
│     └─ utils/                # watermark 水印、ble 蓝牙、geo 定位
├─ docs/
│  ├─ 接口文档.md
│  ├─ 数据库设计.md
│  └─ 硬件蓝牙协议.md
├─ start.bat                   # Windows 一键启动（自动起库 + 建表 + 起服务 + 开浏览器）
├─ stop.bat                    # 一键停止
├─ scripts/
│  ├─ db-init.mjs              # 便携版 MariaDB 首次初始化（免管理员权限）
│  └─ dev-db.ps1               # 便携版数据库单独启停
├─ runtime/                    # 便携版 MariaDB 与数据目录（约 290MB，不入仓库）
├─ docker-compose.yml          # MySQL + Redis
└─ README.md
```

## 一键启动（Windows）

装好 Node.js 18+ 之后，双击 `start.bat` 即可，其余全部自动完成：

1. 检查 Node.js
2. 没有 `server\.env` 就按默认配置生成（数据库 `root/root123`，Redis 用进程内模式）
3. 起数据库：3306 已有数据库就直接复用；否则用 `runtime\mariadb` 里的便携版，首次运行自动初始化数据目录；本地没有便携版会询问是否自动下载（约 90MB，清华镜像）
4. 缺依赖自动 `npm install`
5. 建表并写入演示数据
6. 分别开窗口起 API（8080）和前端（5173），就绪后自动打开浏览器

停止双击 `stop.bat`：只结束 8080 / 5173 上的进程和 `runtime` 目录下的 mysqld，不会误杀你本机其它数据库。

**发给别人**：把整个项目目录打包发过去（可排除 `node_modules`、`runtime`、`dist` 减小体积），对方解压后双击 `start.bat`，缺的便携数据库会自动下载。注意批处理文件必须保持 CRLF 换行，否则 CMD 会解析报错。

## 手动启动

前置：Node.js ≥ 18，MySQL 8，Redis（或直接 `docker compose up -d`）。

```
# 1. 启动依赖
docker compose up -d

# 2. 服务端
cd server
cp .env.example .env          # 按实际情况修改 DB / Redis / 密钥
npm install
npm run migrate               # 建库建表 + 写入演示数据
npm run dev                   # http://localhost:8080

# 3. 前端（另开终端）
cd web
npm install
npm run dev                   # http://localhost:5173
```

手机真机调试：`npm run dev` 已开启 `--host`，用同一局域网访问电脑 IP:5173。**摄像头与 Web Bluetooth 需要 HTTPS 或&#x20;**[localhost](https://localhost)**&#x20;安全上下文**，真机调试推荐用 `npx localtunnel` / `ngrok` 暴露 HTTPS 地址。

### 没有 Docker 怎么办

本机没装 Docker / MySQL / Redis 也能跑，`start.bat` 已经把这条路走通了。想单独控制数据库时：

```
# 启动/停止/查看本地数据库
powershell -ExecutionPolicy Bypass -File scripts\dev-db.ps1 start
powershell -ExecutionPolicy Bypass -File scripts\dev-db.ps1 status
powershell -ExecutionPolicy Bypass -File scripts\dev-db.ps1 stop
```

便携库的目录约定：程序在 `runtime\mariadb`，数据在 `runtime\mariadb-data`（都是相对项目的路径，整个目录拷走即可换机器）。首次初始化由 `scripts/db-init.mjs` 完成——`mysql_install_db.exe` 在非管理员权限下会卡在注册 Windows 服务，所以改为直接调 `mysqld --bootstrap` 装载系统表并补建 root 账号。

Redis 不装也行：把 `.env` 里的 `REDIS_URL` 设为 `memory`，服务端会用 `server/src/memory-redis.js` 的进程内实现（只实现了本项目用到的命令子集）。

| 模式                       | 适用场景      | 说明                     |
| ------------------------ | --------- | ---------------------- |
| `redis://127.0.0.1:6379` | 生产 / 多实例  | 延时队列与 nonce 跨进程共享      |
| `memory`                 | 本地开发 / 演示 | 数据不持久化，重启后队列与 nonce 清空 |

> `memory`
>
>  模式没有分布式能力，压测和多实例部署必须换真实 Redis。

### 演示账号



| 角色  | 用户名      | 密码       | 说明                     |
| --- | -------- | -------- | ---------------------- |
| 主账号 | `master` | `123456` | 邀请码 `DEMO66`，已配置 3 个关卡 |
| 从账号 | `slave`  | `123456` | 已绑定 master，绑定了一台演示设备   |

## 功能实现对照



| 需求                       | 实现位置                                                          |
| ------------------------ | ------------------------------------------------------------- |
| 邀请码 / 二维码绑定、主账号确认        | `routes/bind.js`；`views/MasterHome.vue` 用 `qrcode` 生成可扫可存的绑定二维码，从账号扫码后自动带入邀请码 |
| 单方解绑 / 申请解绑需同意           | `bind.js` 的 `unbind` 与 `unbind-request` + `unbind-approve`    |
| 一主多从、一从一主                | `apply` / `approve` 事务内 `FOR UPDATE` 校验                       |
| 任务配置（名称、时段、重复、拍照、硬件类型）   | `routes/task.js`，`views/TaskEdit.vue`                         |
| 配置变更留痕                   | `task_log` 表，前后快照 JSON                                        |
| 现场拍摄 + 水印（执行人 / 时间 / 位置） | `utils/watermark.js` 画布合成，服务端二次校验水印时间与昵称                      |
| 照片 ≤ 2MB、首屏 < 2s         | 逐级压缩到 2MB 内；Vite 路由懒加载                                        |
| 状态机与关卡阻断                 | `services/level.js`，入口接口返回 403 `LEVEL_LOCKED`                 |
| 状态变更事务防并发                | `withTransaction` + 行锁 + 唯一键                                  |
| 超时 / 验证不通过触发硬件           | `jobs/scheduler.js` 的 `TIMEOUT_CHECK`，`checkin.js` 的验收分支      |
| 指令签名防伪造                  | `punish.js` HMAC 签名，`docs/硬件蓝牙协议.md`                          |
| 强度上限 / 超时停止 / 急停         | `config.punish` 钳制 + `/punish/emergency-stop` + 前端急停大按钮       |
| HTTPS、鉴权、防重放             | `middleware.replayGuard`，前端 `api.js` 自动签名                     |
| iOS 蓝牙降级                 | `utils/ble.js` 的能力探测与原生桥接                                     |

## 关键设计说明

**关卡锁定只在服务端生效。** `GET /api/levels` 返回的 `locked` 只是展示字段，真正的拦截在 `GET /api/levels/:taskId/entry` 和 `POST /api/checkin` 里由 `assertLevelEntry` 完成，前端改 JS 绕不过去。

**打卡照片防作弊。** 三道关卡：前端禁止相册（只能取 `getUserMedia` 流 + canvas 截图）；水印时间与提交时间偏差超过 2 分钟直接拒绝；照片落盘后算 SHA256 存库，后续可校验原图未被替换。

**延时任务。** 任务创建后由 `seedTodayJobs()` 把「开始提醒」和「超时判定」两个 job 写入 Redis ZSET，2 秒一轮消费，`ZREM` 成功才执行，多实例部署不会重复触发；另有每分钟补扫兜住跨天与 Redis 重启。

**硬件安全边界。** `normalizeCommand()` 把动作限定在白名单内，强度取 `min(设备上限, 全局上限)`，时长封顶 3000ms；同一账号每小时最多触发 3 次；急停接口不设角色门槛，谁都能停。

## 待确认事项（对应需求文档第六节）



1. **iOS 降级形态**：目前封装了 `window.__nativeBle` 桥接占位，具体落地是小程序还是原生 App 需要确定。

2. **硬件选型与协议**：`docs/硬件蓝牙协议.md` 里的 GATT UUID 是常见串口透传方案，需与实际模组对齐。

3. **惩罚强度业务规则**：现在是「超时→提示灯、验证不通过→蜂鸣」，可按需调整但必须保留上限与急停。

4. **是否面向未成年用户**：`account.is_minor` 与 `guardian_consent_at` 字段已留好，防沉迷时段限制尚未在调度器里生效，需要明确规则后再补。

5. **对象存储**：`services/storage.js` 的 `s3` 分支是占位，生产需要接入实际 SDK 并配置签名 URL 防盗链。