import { useEffect } from 'react'
import {
  BookOpen,
  CheckCircle2,
  ExternalLink,
  HardDrive,
  ShieldCheck,
  Smartphone,
  Tv,
  X,
} from 'lucide-react'
import { BUILD_WORKFLOW_URL, DOWNLOAD_LINKS, ISSUES_URL, REPO_URL } from '../data/content'
import type { ModalId } from '../types'

interface HelpModalProps {
  modalId: ModalId
  onClose: () => void
}

const MODAL_META: Record<
  ModalId,
  { title: string; subtitle: string; badge: string }
> = {
  fnmov: {
    title: '飞牛影视（FnMOV）接入指南',
    subtitle: '零插件直连 · 兼容层自动识别 · .strm 解析与 ISO 服务端 HLS 转码',
    badge: 'FnMOV 专属',
  },
  ios: {
    title: 'iOS / iPadOS 重签安装说明',
    subtitle: '官方 Release 未签名 IPA 获取与个人自签 / 企业证书重签必读',
    badge: 'iOS 15.5+',
  },
  tv: {
    title: 'Android TV / 电视盒子安装教程',
    subtitle: '分架构 APK 选择、U 盘 / ADB 侧载与客厅大屏遥控调优',
    badge: 'TV 大屏',
  },
  smb: {
    title: 'SMB / NAS 局域网发现与挂载指南',
    subtitle: 'NetBIOS + 445 端口自动扫描、共享列表浏览与 UNC 路径直粘',
    badge: 'LAN / NAS',
  },
  legal: {
    title: '免责声明与隐私说明',
    subtitle: '本地优先隐私原则、内容合规说明与 GPL-3.0 独立衍生声明',
    badge: '隐私与合规',
  },
}

export function HelpModal({ modalId, onClose }: HelpModalProps) {
  const meta = MODAL_META[modalId]

  useEffect(() => {
    const prevOverflow = document.body.style.overflow
    document.body.style.overflow = 'hidden'

    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key === 'Escape') onClose()
    }
    window.addEventListener('keydown', onKeyDown)
    return () => {
      document.body.style.overflow = prevOverflow
      window.removeEventListener('keydown', onKeyDown)
    }
  }, [onClose])

  const renderIcon = () => {
    switch (modalId) {
      case 'fnmov':
        return <BookOpen className="h-5 w-5 text-[#ff9f1c]" />
      case 'ios':
        return <Smartphone className="h-5 w-5 text-[#ff9f1c]" />
      case 'tv':
        return <Tv className="h-5 w-5 text-[#ff9f1c]" />
      case 'smb':
        return <HardDrive className="h-5 w-5 text-[#ff9f1c]" />
      default:
        return <ShieldCheck className="h-5 w-5 text-[#ff9f1c]" />
    }
  }

  return (
    <div
      role="dialog"
      aria-modal="true"
      aria-labelledby="help-modal-title"
      data-testid={`help-modal-${modalId}`}
      className="animate-modal-backdrop fixed inset-0 z-50 flex items-center justify-center bg-black/82 p-4 backdrop-blur-lg sm:p-6"
      onClick={onClose}
    >
      <div
        className="animate-modal-panel flex max-h-[88vh] w-full max-w-2xl flex-col overflow-hidden rounded-3xl border border-white/15 bg-[#0b0e15] shadow-[0_32px_90px_-24px_rgba(0,0,0,0.95)]"
        onClick={(e) => e.stopPropagation()}
      >
        {/* Header */}
        <div className="flex items-start justify-between gap-4 border-b border-white/[0.08] bg-[#10141f] px-5 py-4 sm:px-6 sm:py-5">
          <div className="flex items-start gap-3.5">
            <div className="flex h-10 w-10 shrink-0 items-center justify-center rounded-xl border border-[#ff9f1c]/30 bg-[#ff9f1c]/12">
              {renderIcon()}
            </div>
            <div>
              <div className="flex flex-wrap items-center gap-2">
                <h3
                  id="help-modal-title"
                  className="text-base font-extrabold text-white sm:text-lg"
                >
                  {meta.title}
                </h3>
                <span className="rounded-full border border-[#ff9f1c]/35 bg-[#ff9f1c]/12 px-2.5 py-0.5 text-[11px] font-semibold text-amber-300">
                  {meta.badge}
                </span>
              </div>
              <p className="mt-1 text-xs text-zinc-400">{meta.subtitle}</p>
            </div>
          </div>

          <button
            type="button"
            data-testid="help-modal-close"
            onClick={onClose}
            aria-label="关闭弹窗"
            className="inline-flex h-9 w-9 shrink-0 cursor-pointer items-center justify-center rounded-xl border border-white/10 bg-white/[0.05] text-zinc-300 transition hover:border-[#ff9f1c]/50 hover:text-white"
          >
            <X className="h-5 w-5" />
          </button>
        </div>

        {/* Scrollable Content */}
        <div className="flex-1 space-y-5 overflow-y-auto px-5 py-5 text-xs leading-relaxed text-zinc-300 sm:px-6 sm:text-sm">
          {modalId === 'fnmov' && (
            <>
              <div className="rounded-2xl border border-[#ff9f1c]/25 bg-[#ff9f1c]/[0.07] p-4">
                <div className="font-bold text-amber-200">一分钟快速接入</div>
                <ol className="mt-2 list-decimal space-y-1.5 pl-4 text-zinc-200">
                  <li>
                    打开 DSPlay，在「添加服务器」中选择{' '}
                    <strong className="text-white">Jellyfin</strong> 协议。
                  </li>
                  <li>
                    填入飞牛影视的访问地址（如{' '}
                    <code className="rounded bg-black/40 px-1.5 py-0.5 text-amber-300">
                      http://NAS内网IP:5666
                    </code>
                    ）与飞牛账号密码即可登录。
                  </li>
                  <li>
                    <strong className="text-amber-300">关键提示：</strong>
                    兼容层按服务端名称自动识别（包含{' '}
                    <code className="rounded bg-black/40 px-1.5 py-0.5 text-amber-300">
                      FnMOV
                    </code>{' '}
                    或{' '}
                    <code className="rounded bg-black/40 px-1.5 py-0.5 text-amber-300">
                      飞牛
                    </code>
                    ）。如果在飞牛后台修改过服务器名称，请务必保留这两个关键字之一。
                  </li>
                </ol>
              </div>

              <div>
                <h4 className="font-bold text-white">四大专属增强能力</h4>
                <ul className="mt-2.5 space-y-2">
                  {[
                    '自动隐藏空推荐页：规避 FnMOV 推荐接口每库仅返回一排「最近添加」的问题，直接进入完整「浏览」海报网格。',
                    '鉴权头自动适配：HLS 播放列表与分片请求按 FnMOV 要求自动使用裸访问令牌，单次播放内透明覆写请求头。',
                    '.strm 直链解析：主动调用 FnMOV 播放接口解析 .strm 背后的真实直链后直放，若解析失败自动回落标准路径。',
                    'ISO 蓝光原盘走服务端 HLS 转码：避免把整张 UDF 镜像直接喂给解复用器报错，支持正常起播、暂停与任意拖动进度。',
                  ].map((item) => (
                    <li key={item} className="flex items-start gap-2">
                      <CheckCircle2 className="mt-0.5 h-4 w-4 shrink-0 text-[#ff9f1c]" />
                      <span>{item}</span>
                    </li>
                  ))}
                </ul>
              </div>

              <div className="rounded-2xl border border-white/10 bg-white/[0.03] p-4 text-xs text-zinc-400">
                <div className="font-semibold text-zinc-200">ISO 播放温馨提示</div>
                <p className="mt-1.5">
                  首次打开 ISO 原盘需要飞牛服务端先生成 HLS 播放列表，起播会比普通文件慢几秒；当前固定使用默认音轨，字幕由播放器直接加载同目录外挂字幕，画质与 HDR 表现取决于飞牛服务端转码能力。
                </p>
              </div>
            </>
          )}

          {modalId === 'ios' && (
            <>
              <div className="rounded-2xl border border-[#ff9f1c]/25 bg-[#ff9f1c]/[0.07] p-4">
                <div className="font-bold text-amber-200">IPA 核心包信息</div>
                <div className="mt-2 grid gap-2 sm:grid-cols-2">
                  <div className="rounded-xl bg-black/35 px-3 py-2">
                    <div className="text-[11px] text-zinc-400">Bundle ID</div>
                    <div className="font-mono font-semibold text-amber-300">
                      io.github.fu5502.dsplay
                    </div>
                  </div>
                  <div className="rounded-xl bg-black/35 px-3 py-2">
                    <div className="text-[11px] text-zinc-400">系统与架构要求</div>
                    <div className="font-semibold text-white">
                      最低 iOS 15.5 · iPhone / iPad 通用
                    </div>
                  </div>
                </div>
                <p className="mt-3 text-xs text-amber-100/90">
                  重要：未签名 IPA 内包含全部 <strong className="text-white">30 个嵌套动态 framework</strong>
                  （Libmpv、ffmpeg 全套、Flutter、Sentry 等），重签时必须连同全部 30 个嵌套 framework 一并重签，否则启动会闪退。
                </p>
              </div>

              <div>
                <h4 className="font-bold text-white">步骤 1：获取未签名 IPA</h4>
                <ol className="mt-2 list-decimal space-y-1.5 pl-4">
                  <li>
                    推荐直接从 GitHub Releases 下载官方最新{' '}
                    <a
                      href={DOWNLOAD_LINKS.iosIpa}
                      className="font-semibold text-amber-300 underline underline-offset-2"
                    >
                      dsplay-ios.ipa
                    </a>
                    。
                  </li>
                  <li>
                    如需自选提交或自行触发测试构建，也可前往仓库的{' '}
                    <a
                      href={BUILD_WORKFLOW_URL}
                      target="_blank"
                      rel="noopener noreferrer"
                      className="inline-flex items-center gap-1 font-semibold text-amber-200 underline underline-offset-2"
                    >
                      GitHub Actions Build 工作流
                      <ExternalLink className="h-3 w-3" />
                    </a>
                    ，勾选 <strong>Build iOS</strong> 后在底部 Artifacts 下载{' '}
                    <code className="rounded bg-white/10 px-1.5 py-0.5">ios-ipa</code>。
                  </li>
                </ol>
              </div>

              <div>
                <h4 className="font-bold text-white">步骤 2：选择签名方式</h4>
                <div className="mt-2 grid gap-3 sm:grid-cols-2">
                  <div className="rounded-2xl border border-white/10 bg-white/[0.03] p-4">
                    <div className="font-semibold text-white">
                      个人 Apple ID 自签
                    </div>
                    <p className="mt-1.5 text-xs text-zinc-400">
                      使用 Sideloadly / AltStore / SideStore 导入 IPA。证书有效期 7 天、最多 3 个自签 App；iOS 16+ 需开启「开发者模式」并在「设置 → 通用 → VPN 与设备管理」中信任描述文件。
                    </p>
                  </div>
                  <div className="rounded-2xl border border-white/10 bg-white/[0.03] p-4">
                    <div className="font-semibold text-white">
                      企业证书重签（.p12 + .mobileprovision）
                    </div>
                    <p className="mt-1.5 text-xs text-zinc-400">
                      无需开启开发者模式，务必开启「重签所有嵌套 Framework」选项。若证书被吊销，使用新证书并以<strong>同一 Bundle ID</strong> 覆盖安装即可保留本地数据。
                    </p>
                  </div>
                </div>
              </div>
            </>
          )}

          {modalId === 'tv' && (
            <>
              <div>
                <h4 className="font-bold text-white">1. 选择正确的 APK 架构</h4>
                <ul className="mt-2 space-y-2">
                  <li className="flex items-start gap-2">
                    <CheckCircle2 className="mt-0.5 h-4 w-4 shrink-0 text-[#ff9f1c]" />
                    <span>
                      <strong className="text-white">arm64-v8a（首选推荐）：</strong>
                      适用于绝大多数现代 64 位 Android TV、当贝/芝杜/Shield 等电视盒子。
                    </span>
                  </li>
                  <li className="flex items-start gap-2">
                    <CheckCircle2 className="mt-0.5 h-4 w-4 shrink-0 text-[#ff9f1c]" />
                    <span>
                      <strong className="text-white">armeabi-v7a：</strong>
                      适用于仅运行 32 位系统的老款电视或入门级盒子。
                    </span>
                  </li>
                </ul>
              </div>

              <div>
                <h4 className="font-bold text-white">2. U 盘拷贝或 ADB 无线安装</h4>
                <p className="mt-1.5 text-zinc-400">
                  可直接将 APK 拷贝至 U 盘通过电视文件管理器安装；若设备已开启网络调试，亦可在电脑端通过 ADB 一键推送安装：
                </p>
                <pre className="mt-2 overflow-x-auto rounded-xl border border-white/10 bg-black/60 p-3 font-mono text-xs text-amber-200">
{`adb connect <电视局域网IP>:5555
adb install -r dsplay-android-arm64-v8a.apk`}
                </pre>
              </div>

              <div className="rounded-2xl border border-white/10 bg-white/[0.03] p-4">
                <div className="font-semibold text-white">3. 客厅大屏最佳实践</div>
                <ul className="mt-2 space-y-1.5 text-xs text-zinc-400">
                  <li>
                    • 使用 <strong className="text-zinc-200">DSPlay Remote</strong>{' '}
                    或扫码配对即可用手机输入服务器地址与账号密码，告别遥控器逐字输入。
                  </li>
                  <li>
                    • 若连接功放或全景声回音壁，可在播放设置中开启「多声道音频直通」与「刷新率匹配」。
                  </li>
                  <li>
                    • 支持直连{' '}
                    <a
                      href={DOWNLOAD_LINKS.androidArm64}
                      className="text-amber-300 underline underline-offset-2"
                    >
                      下载最新 arm64-v8a APK
                    </a>
                    。
                  </li>
                </ul>
              </div>
            </>
          )}

          {modalId === 'smb' && (
            <>
              <div>
                <h4 className="font-bold text-white">局域网自动发现原理</h4>
                <p className="mt-1.5">
                  在挂载 SMB / NAS 存储时，DSPlay 会同时发起{' '}
                  <strong className="text-white">NetBIOS 广播</strong> 与{' '}
                  <strong className="text-white">TCP 445 端口探测</strong>
                  ，自动列出同一局域网内的群晖、极空间、威联通、飞牛 NAS 与 Windows 共享主机，点选设备后即可直接拉取并浏览共享文件夹列表。
                </p>
              </div>

              <div className="rounded-2xl border border-[#ff9f1c]/25 bg-[#ff9f1c]/[0.07] p-4">
                <div className="font-bold text-amber-200">
                  支持直接粘贴 UNC 路径快速挂载
                </div>
                <p className="mt-1.5 text-zinc-200">
                  如果在路由器开启了 AP 隔离、跨 VLAN 子网或防火墙屏蔽了局域网广播导致未发现设备，可以直接在主机地址框粘贴标准 UNC 路径，DSPlay 会自动拆解主机与共享名：
                </p>
                <pre className="mt-2 overflow-x-auto rounded-xl border border-white/10 bg-black/50 p-3 font-mono text-xs text-amber-300">
                  {String.raw`\\192.168.1.100\Movies
\\NAS-HOST\Media\4K`}
                </pre>
              </div>

              <div className="rounded-2xl border border-white/10 bg-white/[0.03] p-4 text-xs text-zinc-400">
                <div className="font-semibold text-zinc-200">排查建议</div>
                <ul className="mt-1.5 space-y-1">
                  <li>• 请确保 NAS 后台已启用 SMB2 / SMB3 服务，并赋予访问账号对应共享目录的只读或读写权限。</li>
                  <li>• 手机端访问局域网 NAS 时，请确认已连接到同一局域网 Wi-Fi 且未开启全局代理劫持内网流量。</li>
                </ul>
              </div>
            </>
          )}

          {modalId === 'legal' && (
            <>
              <div>
                <h4 className="font-bold text-white">本地优先与隐私保护</h4>
                <p className="mt-1.5">
                  DSPlay 是一款纯开源、本地优先的跨平台媒体库客户端。本官网提供账号登录入口（
                  <code className="rounded bg-white/10 px-1.5 py-0.5 text-zinc-200">
                    /login
                  </code>
                  ），账号用于跨设备同步媒体库与观看进度，数据在客户端加密后上传，服务端只保存密文；除注册所需的邮箱外，官网不收集、不追踪其他个人身份信息。客户端内您配置的媒体服务器地址、网盘 OAuth 凭证、SMB 共享密码与本地观看记录均仅保存在您的本地设备或您自行部署的{' '}
                  <code className="rounded bg-white/10 px-1.5 py-0.5 text-zinc-200">
                    media_library
                  </code>{' '}
                  自有服务器中。
                </p>
              </div>

              <div>
                <h4 className="font-bold text-white">内容免责声明</h4>
                <p className="mt-1.5">
                  DSPlay 仅作为通用影音播放与媒体库管理工具，软件本身不内置、不提供、也不分发任何受版权保护的影视、音频或直播内容。用户接入的任何媒体服务器、网盘资源、局域网片源及 IPTV 列表均由用户自行管理并对合法合规性承担全部责任。
                </p>
              </div>

              <div className="rounded-2xl border border-white/10 bg-white/[0.03] p-4 text-xs text-zinc-400">
                <div className="font-semibold text-zinc-200">开源许可与反馈渠道</div>
                <p className="mt-1.5">
                  DSPlay 基于开源项目 Plezy 与 TTPlay 二次开发，作为独立衍生版本遵循 GPL-3.0 开源协议发布，与上游项目无官方背书或隶属关系。如遇问题或有合规咨询，请前往{' '}
                  <a
                    href={REPO_URL}
                    target="_blank"
                    rel="noopener noreferrer"
                    className="text-amber-300 underline underline-offset-2"
                  >
                    GitHub 仓库
                  </a>{' '}
                  或提交{' '}
                  <a
                    href={ISSUES_URL}
                    target="_blank"
                    rel="noopener noreferrer"
                    className="text-amber-300 underline underline-offset-2"
                  >
                    Issues
                  </a>
                  。
                </p>
              </div>
            </>
          )}
        </div>

        {/* Footer */}
        <div className="flex items-center justify-between border-t border-white/[0.08] bg-[#0e1118] px-5 py-3.5 sm:px-6">
          <span className="text-[11px] text-zinc-500">按 Esc 键可随时关闭窗口</span>
          <button
            type="button"
            onClick={onClose}
            className="btn-primary cursor-pointer rounded-xl px-4 py-2 text-xs font-bold"
          >
            我知道了
          </button>
        </div>
      </div>
    </div>
  )
}
