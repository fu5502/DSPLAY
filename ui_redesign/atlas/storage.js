/* DSPLAY 四端图册 · 挂载、识别与直播。节目、账号、设备、地址及统计均为演示数据。 */
(() => {
  const all = ['phone', 'tablet', 'desktop', 'tv'];
  const editors = ['phone', 'tablet', 'desktop'];
  const storage = '存储与文件';
  const metadata = '扫描与识别';
  const management = '服务端管理';
  const family = '家庭媒体源 · 保留实现';
  const retained = '服务端管理 · 保留实现';
  const iptv = 'IPTV 订阅';
  const live = '直播与录制';
  const screens = 'lib/screens/';
  const pages = [];
  function page(id, group, title, source, kind, before, after, notes, devices = all, overrides) {
    pages.push({
      id, group, title, kind, before, after, notes, devices, source: source.startsWith('lib/') ? source : screens + source,
      ...(overrides ? { overrides } : {}),
    });
  }
  const mounts = 'storage/mounts_screen.dart';
  const mountEdit = 'storage/mount_edit_screen.dart';
  const cloudList = 'sources/cloud_sources_screen.dart';
  const cloudEdit = 'sources/cloud_source_edit_screen.dart';
  const serverMounts = 'dsplay_admin/dsplay_mounts_screen.dart';
  const external = 'dsplay_admin/dsplay_external_servers_screen.dart';
  const itemEditor = 'dsplay_admin/dsplay_item_admin_dialogs.dart';
  const iptvSource = 'iptv/iptv_sources_screen.dart';
  const iptvChannel = 'iptv/iptv_screen.dart';

  page('storage-mounts', storage, '存储挂载', mounts, 'list',
    {title:'存储挂载', rows:[['家庭 NAS','SMB · 在线 · 128 个视频'],['夸克网盘','已同步片库 · 点击在本机授权网盘'],['旅行硬盘','本地文件夹 · 尚未扫描']], actions:['添加挂载','浏览文件','全盘扫描','移除']},
    {title:'我的存储', sections:['可播放','需要处理'], rows:[['家庭 NAS','在线 · 128 个视频'],['旅行硬盘','待扫描 · 本地目录'],['夸克网盘','待授权 · 片库已同步']], actions:['添加存储','授权网盘'], hint:'挂载卡片显示可用状态，可从卡片进入文件目录。'},
    '按当前设备的可播放状态整理来源，将待授权、待选目录直接写在卡片第二行。');
  page('storage-kind', storage, '选择挂载类型', mountEdit, 'choice',
    {title:'添加挂载', rows:[['本地文件夹','本机或外接硬盘上的文件夹'],['WebDAV','WebDAV 服务器，包括 OpenList 和 AList'],['SMB','局域网中的 NAS 或 Windows 共享'],['夸克网盘','扫码登录']]},
    {title:'要添加哪里的影片？', rows:[['本机或硬盘','本地文件夹'],['家庭 NAS / 电脑共享','SMB 共享文件夹'],['WebDAV 服务','NAS、OpenList 或 AList'],['夸克网盘','使用夸克 App 扫码']]},
    '用设备或存放位置作为首行标题，协议名保留在副标题中，方便已知协议的用户定位。', all,
    {phone:{before:{sections:['本地存储','网络存储','云盘存储'], rows:[['本地文件夹','本地存储'],['SMB','网络存储'],['WebDAV','网络存储'],['夸克网盘','云盘存储']]}}});
  page('storage-local', storage, '本地目录挂载', mountEdit, 'form',
    {title:'添加挂载', sections:['连接','媒体库','高级'], fields:[['文件夹路径','/Media/Films'],['名称','旅行硬盘'],['自动增量扫描','关闭'],['忽略目录','/Photos']], actions:['测试并保存']},
    {title:'添加本地目录', fields:[['文件夹路径','/Media/Films'],['在片库中显示为','旅行硬盘'],['自动检查变更','首次手动扫描后可用'],['扫描范围','全部目录 · 可设置排除项']], actions:['验证并保存目录']},
    '先选目录再命名，增量扫描开关就地说明首次扫描条件。桌面支持系统目录选择器，移动与电视端使用路径输入。', all,
    {desktop:{before:{actions:['浏览','测试并保存']},after:{actions:['选择文件夹','验证并保存目录']}}});
  page('storage-smb', storage, 'SMB 共享挂载', mountEdit, 'form',
    {title:'添加挂载', fields:[['服务器','nas.example'],['共享名称','Media'],['备用服务器（可选）','留空'],['用户名 / 密码','家庭账号'],['扫描目录','/Movies']], sections:['连接','媒体库','高级'], actions:['测试并保存']},
    {title:'连接家庭 NAS 或电脑', fields:[['服务器','nas.example'],['共享文件夹名','Media'],['登录账号','匿名或用户名和密码'],['扫描范围','/Movies'],['备用服务器与域','展开高级连接设置']], actions:['连接并保存']},
    '前两项组成共享地址，账号和目录分别成组；把备用主机与域移到次要位置。');
  page('storage-webdav', storage, 'WebDAV 挂载', mountEdit, 'form',
    {title:'添加挂载', fields:[['URL','https://nas.example/dav'],['备用地址（可选）','每行一个地址'],['用户名 / 密码','选填'],['添加目录','/Films'],['允许自签名证书','关闭']], actions:['测试并保存']},
    {title:'连接 WebDAV', fields:[['主地址','https://nas.example/dav'],['登录账号','用户名和密码 · 选填'],['扫描目录','/Films'],['备用连接','备用地址与证书设置']], actions:['测试连接并保存']},
    '主地址旁保留完整协议，将故障切换地址和证书选项收入可展开区。');
  page('storage-quark', storage, '夸克网盘挂载', mountEdit, 'form',
    {title:'编辑挂载', sections:['连接','媒体库','高级'], fields:[['登录方式','PC 客户端'],['账号信息','普通用户 · 容量 30 GB / 100 GB'],['扫描目录','/电影'],['自动增量扫描','关闭'],['PC 会话凭据','手动粘贴']], actions:['重新登录','测试并保存']},
    {title:'连接夸克网盘', fields:[['网盘授权','已登录 · 普通用户'],['已使用空间','30 GB / 100 GB'],['扫描目录','/电影'],['自动检查变更','首次扫描完成后可开启'],['高级设置','请求间隔、凭据与扫描范围']], actions:['保存网盘','重新扫码']},
    '扫码授权和空间用量集中在账号区，目录与扫描设置单列。当前支持的授权方式为 PC 客户端。');
  page('storage-quark-qr', storage, '夸克扫码授权', 'storage/quark_qr_login_dialog.dart', 'qr',
    {title:'登录夸克网盘', hint:'使用夸克 App 扫码，并在手机上确认登录', actions:['取消']},
    {title:'用夸克 App 扫码', hint:'打开夸克 App 扫一扫，在手机上确认授权。', rows:[['授权状态','等待扫码'],['失效后','在原位置重新获取二维码']], actions:['取消授权']},
    '在二维码下方显示当前步骤，过期时在原位置提供刷新操作，避免退出重进。');
  page('storage-folder-picker', storage, '选择扫描目录', 'storage/storage_folder_picker.dart', 'files',
    {title:'选择文件夹', hint:'/家庭影片', rows:[['返回上一级','根目录'],['电影','文件夹'],['纪录片','文件夹'],['电视剧','文件夹']], actions:['取消','使用此文件夹']},
    {title:'选择要扫描的文件夹', hint:'根目录 / 家庭影片', rows:[['电影','文件夹'],['纪录片','文件夹'],['电视剧','文件夹']], actions:['返回上一级','选择「家庭影片」']},
    '始终显示当前层级，并在确认按钮写出即将选用的文件夹名。');
  page('storage-browser', storage, '挂载文件浏览', 'storage/storage_browser_screen.dart', 'files',
    {title:'电影', rows:[['经典影片','文件夹'],['山野来信.mkv','3.2 GB'],['夜航.mp4','1.1 GB']], actions:['刷新']},
    {title:'电影', hint:'家庭 NAS / 媒体 / 电影', rows:[['经典影片','文件夹'],['山野来信.mkv','MKV 视频 · 3.2 GB'],['夜航.mp4','MP4 视频 · 1.1 GB']], actions:['刷新目录']},
    '增加来源与目录层级，文件行展示格式和大小，进入文件后保留返回位置。');
  page('storage-preview', storage, '挂载文件预览', 'storage/storage_preview_screen.dart', 'player',
    {title:'山野来信.mkv', hero:'山野来信', hint:'00:24 / 01:32:08', actions:['暂停','拖动进度条']},
    {title:'山野来信.mkv', hero:'山野来信', hint:'文件预览 · 00:24 / 01:32:08', actions:['暂停','定位进度','返回目录']},
    '预览只保留进度与播放暂停，文件名和返回目录放在稳定位置，便于连续核对素材。');
  page('storage-remove', storage, '移除挂载确认', mounts, 'overlay',
    {title:'移除挂载？', hint:'将移除“家庭 NAS”。存储上的文件不会被改动。', actions:['取消','移除']},
    {title:'移除「家庭 NAS」？', rows:[['将移除','这条挂载配置'],['继续保留','存储设备上的原文件']], actions:['保留挂载','移除挂载']},
    '按钮指向具体对象，在确认前列明挂载配置与原文件各自的影响。');
  page('storage-full-scan', metadata, '全盘扫描确认', 'lib/widgets/library_scan_controls.dart', 'overlay',
    {title:'全盘扫描', hint:'从头扫描所选媒体源的挂载目录，并重新刮削元数据。', rows:[['媒体库索引','找不到的文件会从媒体库移除。']], actions:['取消','全盘扫描']},
    {title:'重新扫描家庭 NAS？', rows:[['扫描范围','这个媒体源的挂载目录'],['完成后','更新影片资料，从片库移除已找不到的文件']], actions:['暂不扫描','开始全盘扫描']},
    '确认框首屏写明扫描范围、耗时与索引变化；从首页操作时可显示全部来源。');
  page('storage-stop-scan', metadata, '停止更新确认', 'lib/widgets/library_scan_controls.dart', 'overlay',
    {title:'停止当前更新？', hint:'当前扫描或刮削将停止，已经保存的变更会保留。', actions:['取消','停止扫描']},
    {title:'停止这次片库更新？', rows:[['当前任务','家庭 NAS · 全盘扫描'],['停止后','已保存的更新会保留']], actions:['继续更新','停止更新']},
    '将继续和停止写成完整动作，分别说明正在停止的任务与已保存部分。');
  page('storage-metadata-service', metadata, '客户端刮削设置', 'storage/scraper_settings_screen.dart', 'settings',
    {title:'刮削设置', rows:[['官方元数据服务','DSPLAY 官方通用元数据服务'],['已启用的数据源','TMDB · 豆瓣 · Bangumi'],['元数据语言','zh-CN']], actions:['测试元数据服务']},
    {title:'影片资料与语言', rows:[['资料语言','简体中文（zh-CN）'],['元数据服务','DSPLAY 官方服务'],['可用资料源','TMDB、豆瓣、Bangumi']], actions:['测试服务连接']},
    '用中文语言名称展示可调偏好，服务检测回执紧贴测试按钮。');
  page('storage-manual-match', metadata, '本地条目手动匹配', 'storage/manual_match_dialog.dart', 'search',
    {title:'手动匹配', hint:'/电影/山野来信.2024.mkv', fields:[['标题','山野来信'],['年份','2024']], tabs:['电影','剧集'], rows:[['山野来信（2024）','TMDB · Letters from the Hills'],['山野来信（2018）','TMDB · 另一作品']], actions:['取消']},
    {title:'为本地文件匹配影片', hint:'原文件 · 山野来信.2024.mkv', tabs:['电影','剧集'], fields:[['片名 / 年份','山野来信 · 2024'],['片库分类','自动分类']], rows:[['山野来信','2024 · TMDB · Letters from the Hills'],['山野来信','2018 · TMDB · 同名作品']], actions:['选用此条目']},
    '原文件名与候选年份同屏，保留电影／剧集和目标分类切换，帮助判别同名作品。');
  page('storage-results', '扫描结果 · 保留实现', '本地扫描结果', 'storage/library_preview_screen.dart', 'list',
    {title:'扫描结果', tabs:['电影','电视剧','动漫','综艺','纪录片','未匹配','未识别'], rows:[['山野来信（2024）','2 个版本 · 1080p，4K'],['夜航（2023）','1080p']]},
    {title:'扫描结果', tabs:['电影','电视剧','动漫','综艺','纪录片','未匹配','未识别'], rows:[['山野来信','2024 · 2 个版本'],['夜航','2023 · 1080p']], hint:'按作品查看版本数，未识别页保留原文件路径。'},
    '源文件保留此预览页，当前主流程未找到直接入口。保留原分类，将未匹配作品与未识别路径区分显示。');
  page('storage-lan', storage, '局域网设备与配对', 'storage/lan_devices_screen.dart', 'list',
    {title:'局域网设备', sections:['配对请求','附近设备','受信任设备'], rows:[['允许伴侣遥控','已开启'],['客厅电视','配对码 3821'],['书房电脑','受信任 · 在线']], actions:['接受','拒绝','配对','移除信任']},
    {title:'局域网设备', sections:['等待确认','已配对','发现设备'], rows:[['客厅电视请求配对','请核对两端显示的 3821'],['书房电脑','已配对 · 在线'],['本机接收遥控','已开启']], actions:['接受配对','拒绝请求','发现设备']},
    '把等待确认的配对请求置顶，设备名与核对码并列，已配对设备单独成组。');

  page('iptv-channels', iptv, 'IPTV 频道', iptvChannel, 'split',
    {title:'家庭直播源', tabs:['全部','收藏','央视频道','地方卫视'], rows:[['CCTV-1 综合','现在 · 晚间新闻'],['CCTV-9 纪录','稍后 20:30 山河纪行'],['江南卫视','城市报道 · 2 线路']], actions:['搜索频道','刷新频道列表','管理 IPTV 源']},
    {title:'电视频道', tabs:['全部','收藏','央视频道','地方卫视'], rows:[['CCTV-1 综合','20:00–20:30 · 晚间新闻'],['CCTV-9 纪录','20:30 · 即将播出《山河纪行》'],['江南卫视','正在播出 · 城市报道']], actions:['搜索频道','切换订阅'], hint:'家庭直播源'},
    '频道名、正在播出和即将播出分别占固定位置。收藏分组随收藏内容显示，节目数据依赖订阅的 EPG。', all,
    {phone:{before:{title:'IPTV',actions:['搜索频道','更多'],hint:'多订阅时在标题下切换；更多内含管理直播源。'},after:{actions:['搜索','切换直播源'],hint:'家庭直播源 · 可横向选择分组'}},
     tv:{after:{hint:'家庭直播源 · 方向键切换频道分组与频道，确定键播放。',actions:['播放所选频道','频道选项']}}});
  page('iptv-channel-search', iptv, 'IPTV 搜索频道', iptvChannel, 'search',
    {title:'搜索频道', fields:[['搜索频道名称或分组','纪录']], rows:[['CCTV-9 纪录','山河纪行'],['纪实频道','行走中国']], actions:['清除筛选']},
    {title:'搜索频道或分组', fields:[['搜索家庭直播源','纪录']], rows:[['CCTV-9 纪录','央视频道 · 山河纪行'],['城市纪录','地方频道 · 行走中国']], actions:['清空搜索']},
    '在本订阅内搜索时同时显示所属分组和节目名，帮助区分相似频道。');
  page('iptv-options', iptv, 'IPTV 频道操作', iptvChannel, 'overlay',
    {title:'江南卫视', rows:[['立即播放',''],['选择线路','2 条'],['收藏频道','']], actions:['取消']},
    {title:'江南卫视', rows:[['播放频道','沿用当前线路'],['选择线路','共 2 条'],['加入收藏','在收藏分组查看']], actions:['返回频道']},
    '操作窗保留频道名，清楚区分直接播放、手动选线和收藏。');
  page('iptv-line', iptv, 'IPTV 选择线路', iptvChannel, 'choice',
    {title:'江南卫视 · 选择线路', rows:[['1　主线路','primary.example'],['2　备用线路','backup.example']], actions:['取消']},
    {title:'江南卫视的播放线路', rows:[['主线路','线路 1 · primary.example'],['备用线路','线路 2 · backup.example']], actions:['返回']},
    '仅在频道有多条线路时展示入口，用线路名和主机名识别选项。');
  page('iptv-subscriptions', iptv, 'IPTV 订阅管理', iptvSource, 'list',
    {title:'IPTV 直播源', rows:[['家庭直播源','M3U · 42 个频道'],['地方台','TXT · 12 个频道']], actions:['添加 IPTV 源','刷新频道列表','编辑','删除']},
    {title:'我的直播订阅', rows:[['家庭直播源','42 个频道 · 有节目单'],['地方台','12 个频道 · TXT']], actions:['添加订阅','刷新频道'],hint:'登录同步账号时可同步订阅。'},
    '让频道规模与节目单状态优先呈现；把编辑与移除收进来源操作。');
  page('iptv-edit', iptv, '添加或编辑 IPTV 订阅', iptvSource, 'form',
    {title:'添加 IPTV 源', fields:[['显示名称（可选）','家庭直播源'],['M3U / TXT 订阅地址','https://tv.example/all.m3u'],['EPG 节目单地址','可选'],['默认 User-Agent','可选'],['默认 Referer','可选']], actions:['取消','校验并保存']},
    {title:'添加直播订阅', fields:[['订阅地址','https://tv.example/all.m3u'],['订阅名称','家庭直播源'],['节目单（EPG）','可从 M3U 自动读取'],['高级请求设置','User-Agent、Referer']], actions:['校验并添加']},
    '地址排在第一项，保留 M3U 内嵌节目单识别，较少修改的播放请求字段折叠展示。');
  page('iptv-remove', iptv, '删除 IPTV 订阅', iptvSource, 'overlay',
    {title:'删除 IPTV 直播源', hint:'确定要从当前同步账号移除「家庭直播源」吗？所有已登录设备将同步移除该直播源。',actions:['取消','删除']},
    {title:'删除「家庭直播源」？',rows:[['影响范围','此同步账号的所有已登录设备'],['将移除','该订阅和它的频道入口']],actions:['保留订阅','删除订阅']},
    '确认框根据来源归属写明仅本设备或同步账号下的所有设备，两种操作范围一眼可辨。');
  page('live-guide', live, '服务器直播节目指南', 'livetv/tabs/guide_tab.dart', 'schedule',
    {title:'直播电视', tabs:['节目指南','正在播出','录制内容'], rows:[['01　综合频道','19:30 城市报道　20:00 晚间新闻'],['02　纪录频道','19:50 江河之上　20:30 山河纪行'],['03　音乐频道','20:00 今夜有声　20:50 音乐现场']], actions:['今天','现在','搜索节目指南','收藏']},
    {title:'电视节目单', tabs:['节目单','正在播出','录制'], rows:[['综合频道','19:30 城市报道　20:00 晚间新闻'],['纪录频道','19:50 江河之上　20:30 山河纪行'],['音乐频道','20:00 今夜有声　20:50 音乐现场']], hint:'今天 · 20:12', actions:['回到现在','仅看收藏','搜索节目']},
    '固定频道名列，时间轴使用日期和 24 小时制；频道与服务可用后展示，页签随 Plex 和 DVR 能力变化。', all,
    {phone:{after:{hint:'今天 · 20:12 · 横向查看后续节目', actions:['现在','选日期','搜索']}},
     tv:{after:{hint:'今天 · 20:12 · 左右选时段，上下换频道',actions:['节目详情','回到现在']}}});
  page('live-now', live, 'Plex 正在播出', 'livetv/tabs/whats_on_tab.dart', 'grid',
    {title:'正在播出', sections:['热播节目','稍后播出'], rows:[['晚间新闻','综合频道'],['山河纪行','纪录频道'],['今夜有声','音乐频道']]},
    {title:'现在看什么', sections:['正在播出','接下来播出'], rows:[['晚间新闻','综合频道 · 播至 20:30'],['山河纪行','纪录频道 · 20:30 开始'],['今夜有声','音乐频道 · 播至 20:50']], actions:['查看播出安排']},
    '在卡片第二行保留频道和播出信息。有 Plex 直播服务器时才出现，栏目由服务器返回。');
  page('live-airings', live, '系列节目播出安排', 'livetv/live_tv_show_schedule_screen.dart', 'list',
    {title:'山河纪行', rows:[['今天　20:30','河流的故乡 · 纪录频道'],['明天　09:00','河流的故乡 · 纪录频道'],['明天　20:30','山里的路 · 纪录频道']]},
    {title:'山河纪行 · 播出安排', sections:['今天','明天'],rows:[['20:30　河流的故乡','纪录频道'],['09:00　河流的故乡','纪录频道'],['20:30　山里的路','纪录频道']],actions:['查看本场节目']},
    '从 Plex 的系列节目卡进入，按日期分段，每一场保留独立时段和频道。');
  page('live-guide-search', live, '搜索节目指南', 'livetv/guide_search_sheet.dart', 'search',
    {title:'搜索节目指南', fields:[['搜索频道和节目','纪行']], sections:['频道','节目'], rows:[['江河纪行频道','频道 09'],['山河纪行','纪录频道 · 今天 20:30']]},
    {title:'搜索频道或节目', fields:[['输入频道名或节目名','纪行']], sections:['频道','节目'], rows:[['江河纪行频道','09 · 进入频道'],['山河纪行','今天 20:30 · 纪录频道']], actions:['查看节目详情']},
    '频道结果突出频道号，节目结果突出日期时间，区分两种结果的进入目标。');
  page('live-program-detail', live, '直播节目详情', 'livetv/program_details_sheet.dart', 'detail',
    {title:'节目详情', hero:'山河纪行', hint:'纪录频道 · 今天 20:00–20:45', rows:[['内容简介','沿江而行，寻访小城的渡口和人家。']],actions:['播放','录制']},
    {title:'节目详情', hero:'山河纪行', hint:'正在播出 · 纪录频道 · 20:00–20:45',rows:[['本期内容','沿江而行，寻访小城的渡口和人家。']],actions:['观看直播','设置录制']},
    '当前档期和频道靠近播放按钮。预约录制或管理既有规则由后端与账号能力决定。');
  page('live-reorder', live, '收藏频道排序', 'livetv/reorder_favorites_sheet.dart', 'queue',
    {title:'重新排序收藏',rows:[['综合频道','频道 01'],['纪录频道','频道 02'],['音乐频道','频道 03']],actions:['移动','移除']},
    {title:'排列收藏频道',rows:[['01　综合频道','移动位置'],['02　纪录频道','移动位置'],['03　音乐频道','移动位置']],hint:'拖动手柄调整顺序。',actions:['移除所选频道']},
    '在收藏筛选已开启且至少有两个收藏时提供此入口；移动顺序与移除使用独立控件。',all,
    {tv:{after:{hint:'按确定键拿起频道，用上下键移动，再按确定键放下。'}}});
  page('live-recordings', live, '录制计划与规则', 'livetv/tabs/recordings_tab.dart', 'queue',
    {title:'录制内容', sections:['计划录制','录制规则'], rows:[['山河纪行','今天 20:30 · 纪录频道'],['今夜有声','明天 21:00 · 音乐频道'],['山河纪行','系列录制规则']],actions:['刷新','重新评估规则']},
    {title:'我的录制',sections:['即将录制','长期规则'],rows:[['山河纪行','今天 20:30 · 纪录频道'],['今夜有声','明天 21:00 · 音乐频道'],['山河纪行','每集录制 · 管理规则']],actions:['刷新录制计划']},
    '按时间排列单次录制，在下方管理系列规则；有 DVR 时显示此页，重新评估仅限支持该操作的服务器。');
  page('live-record-options', live, '录制选项与规则编辑', 'livetv/record_options_sheet.dart', 'form',
    {title:'录制选项', tabs:['录制单集','录制系列节目'],fields:[['保存到','电视录像'],['录制偏好','由服务端提供']],hint:'山河纪行',actions:['取消','录制']},
    {title:'设置节目录制', tabs:['只录这一集','录制整个系列'], fields:[['录制节目','山河纪行'],['保存位置','电视录像'],['更多录制选项','由当前 DVR 提供']],actions:['确认录制']},
    '把录制范围放在保存位置之前。组件按服务器提供的字段和权限生成，编辑已有规则时主按钮变为保存。');
  page('live-cancel-record', live, '取消单次录制', 'livetv/livetv_recording_actions.dart', 'overlay',
    {title:'取消此次录制？',hint:'将不再录制 山河纪行。',actions:['返回','取消录制']},
    {title:'取消本次《山河纪行》录制？',rows:[['这次播出','今天 20:30 · 纪录频道'],['影响','此次录制将从计划中移除']],actions:['保留录制','取消本次']},
    '将单场播出的日期与开始时间带入确认窗。');
  page('live-delete-rule', live, '删除系列录制规则', 'livetv/livetv_recording_actions.dart', 'overlay',
    {title:'删除录制规则？',hint:'今后将不再录制 山河纪行 的剧集。',actions:['取消','删除规则']},
    {title:'停止录制《山河纪行》系列？',rows:[['规则范围','该节目的后续剧集'],['删除后','后续播出不再按此规则安排录制']],actions:['保留规则','删除系列规则']},
    '明确区别系列规则和单集计划，保留按钮与删除按钮均写明对象。');
  page('live-join', live, '加入已开始的直播', 'video_player/parts/live_tv.dart', 'choice',
    {title:'加入正在进行的会话', rows:[['从头观看','12 分钟前开始'],['观看直播','']]},
    {title:'从哪里开始看？', rows:[['从节目开头','回看已播出的 12 分钟'],['直接看直播','从当前画面开始']]},
    '仅在直播会话具有可回看片段且需要选择时出现，两个选项用日常说法说明起点。');

  page('server-scraper', management, '服务端刮削与元数据', 'dsplay_admin/dsplay_scraper_settings_screen.dart', 'settings',
    {title:'服务端刮削与元数据', sections:['服务器任务状态','TMDB 与核心刮削配置','扩展与兜底数据源'], rows:[['正在扫描 1 · 待刮削 12','未匹配 3'],['TMDB API Key','已配置'],['首选语言','zh-CN'],['扩展数据源','Bangumi、豆瓣、AniList、IMDb、TVDB']], actions:['全部扫描','重试未匹配项','保存']},
    {title:'服务器影片资料', tabs:['任务','识别设置','资料源'], rows:[['扫描中','家庭影片 · 1 个任务'],['等待补全资料','12 项待刮削 · 3 项需重新匹配'],['元数据来源','TMDB 优先，按设置尝试其他来源'],['扫描策略','目录监听与定时任务']], actions:['重试未匹配','保存服务器设置']},
    '在服务器待处理片库中进入。把运行中任务与持久配置拆成可切换区域，保留各资料源单独测试与密钥状态。',editors);
  page('server-match', management, '服务端手工匹配', itemEditor, 'search',
    {title:'手工匹配',fields:[['片名或 ID','山野来信']],tabs:['电影','剧集 / 番剧'], rows:[['山野来信（2024）','TMDB · Letters from the Hills'],['山野来信（2018）','豆瓣 · 同名条目']],actions:['全部已启用源','自动归类','应用此匹配']},
    {title:'匹配服务器影片',fields:[['搜片名或资料 ID','山野来信'],['目标分类','自动归类']],tabs:['电影','剧集 / 番剧'],rows:[['山野来信','2024 · TMDB · Letters from the Hills'],['山野来信','2018 · 豆瓣 · 同名条目']],actions:['选择资料源','使用此匹配']},
    '自建服务器主片库的条目菜单可进入。并列显示候选年份与资料来源，保留直查 ID 与分类覆盖。',editors);
  page('server-edit-metadata', management, '编辑服务端影片资料', itemEditor, 'form',
    {title:'编辑元数据', fields:[['标题 / 原标题','山野来信 / Letters from the Hills'],['年份 / 评分','2024 / 8.0'],['归入分类','电影'],['制作公司 / 宣传语','山风影像 / 在山中等一封信'],['简介','一名邮递员走进山间。'],['锁定元数据','关闭']],actions:['取消','保存']},
    {title:'编辑《山野来信》',sections:['识别信息','展示资料','保护修改'],fields:[['影片名 / 原名','山野来信 / Letters from the Hills'],['年份与分类','2024 · 电影'],['评分与制作公司','8.0 · 山风影像'],['宣传语与简介','在山中等一封信'],['防止自动覆盖','锁定元数据']],actions:['保存到服务器']},
    '从自建服务器影片菜单打开，将锁定选项与保存位置说明放在一起，保留原名和制作资料。',editors);
  page('server-unmatch', management, '取消服务端条目匹配', 'lib/widgets/media_context_menu.dart', 'overlay',
    {title:'取消匹配',hint:'确认将此条目退回至服务器未匹配队列？',actions:['取消','确认']},
    {title:'将《山野来信》退回未匹配？', rows:[['变更','移除当前作品关联'],['下一步','在服务器未匹配列表中重新选择作品']],actions:['保留匹配','退回未匹配']},
    '对自建服务器的电影或剧集显示；确认时展示目标队列与作品名。',editors);
  page('server-tv-restricted', management, '电视端管理访问提示', 'dsplay_admin/dsplay_admin_guard.dart', 'overlay',
    {title:'服务端刮削与元数据',hint:'服务器管理功能仅支持电脑端与手机端。'},
    {title:'请在手机或电脑上管理',rows:[['要编辑的设置','服务器刮削与元数据'],['当前设备','客厅电视']],actions:['返回片库']},
    '此为进入受限管理页时的提示状态。电视端保留返回路径，管理表单仅列在支持的设备中。',['tv']);

  page('family-sources',family,'家庭共享媒体源',cloudList,'list',
    {title:'家庭共享媒体源',rows:[['家庭 NAS','在线 · 已加密同步 · 2 个目录'],['客厅 Jellyfin','已加密同步 · 直连播放']],actions:['同步片库','添加媒体源','扫描全部']},
    {title:'家庭共享来源',rows:[['家庭 NAS','可连接 · 2 个扫描目录'],['客厅 Jellyfin','直连播放 · 登录已同步']],actions:['添加家庭来源','同步家庭片库']},
    '代码保留该页，当前主导航未找到入口。需自建会话和云端来源仓库。电视可查看来源、刷新与同步片库。',all,
    {tv:{before:{actions:['同步片库','刷新']},after:{actions:['同步家庭片库','刷新状态']}}});
  page('family-kind',family,'选择家庭来源类型',cloudEdit,'choice',
    {title:'添加家庭共享媒体源',rows:[['夸克网盘','扫码登录'],['WebDAV / SMB','连接网络目录'],['Emby / Jellyfin','同步凭据，各设备直连'],['IPTV 直播源','同步订阅与节目单']]},
    {title:'为家庭添加来源',sections:['文件与网盘','媒体服务器','直播'],rows:[['夸克网盘','手机扫码授权'],['WebDAV / SMB','连接 NAS 或电脑共享'],['Emby / Jellyfin','家庭媒体服务器'],['IPTV','直播与节目单']]},
    '保留实现。用来源内容分组呈现六种连接方式，帮助区分文件扫描、媒体服务器和直播订阅。',editors);
  const familyTypes = [
    ['quark','夸克网盘',[['显示名称','家庭网盘'],['登录方式','PC 客户端'],['扫描目录','/家庭影片'],['增量检查间隔','首次扫描后开启']],[['网盘授权','夸克 App 扫码'],['家庭显示名称','家庭网盘'],['扫描哪些文件夹','/家庭影片'],['检查变更','完成首次手动扫描后设置']],'将换账号与更改扫描范围区分，列出首次扫描条件。'],
    ['webdav','WebDAV',[['WebDAV 地址','https://nas.example/dav'],['备用地址','可选'],['用户名 / 密码','可选'],['扫描目录','/电影']],[['连接地址','https://nas.example/dav'],['登录账号','家庭账号'],['家庭可用目录','/电影'],['高级连接','备用地址与证书']],'连接成功后选择共享给家庭的目录。'],
    ['smb','SMB',[['主机 / IP 地址','nas.example'],['共享名称','Media'],['用户名 / 密码','可选'],['工作组 / 域','可选'],['扫描目录','/影片']],[['共享位置','nas.example / Media'],['登录身份','家庭账号'],['同步目录','/影片'],['工作组','可选']],'先确认主机与共享名，再选择供家庭扫描的目录。'],
    ['emby','Emby',[['服务器地址','https://emby.example'],['用户名','家庭'],['密码','无密码可留空']],[['Emby 地址','https://emby.example'],['家庭账号','家庭'],['登录密码','输入服务器密码']],'说明各设备使用共享凭据直连 Emby；编辑时保留现有会话选择。'],
    ['jellyfin','Jellyfin',[['服务器地址','https://jellyfin.example'],['用户名','家庭'],['密码','无密码可留空']],[['Jellyfin 地址','https://jellyfin.example'],['家庭账号','家庭'],['登录密码','输入服务器密码']],'以服务器类型为标题，登录与家庭同步的目标清晰可见。'],
    ['iptv','IPTV',[['M3U / TXT 订阅地址','https://tv.example/family.m3u'],['EPG 节目单地址','可选'],['默认 User-Agent','可选'],['默认 Referer','可选']],[['家庭订阅地址','https://tv.example/family.m3u'],['节目单来源','从 M3U 读取或手动输入'],['高级请求设置','User-Agent、Referer']],'突出同步范围和节目单来源，播放请求参数按需展开。'],
  ];
  for (const [id,label,original,revised,change] of familyTypes) {
    page('family-edit-'+id,family,'家庭来源 · '+label,cloudEdit,'form',
      {title:'添加'+label,fields:original,actions:['校验并保存']},
      {title:'添加家庭'+label,fields:revised,actions:['验证并同步到家庭']},
      '家庭来源保留表单。'+change,editors);
  }
  page('family-stop-scan',family,'停止家庭来源扫描',cloudList,'overlay',
    {title:'停止扫描',hint:'已上报的文件会保留在服务端继续刮削，未扫完的目录不会误删旧文件。',actions:['继续扫描','停止扫描']},
    {title:'停止扫描家庭 NAS？',rows:[['已上报部分','继续在服务端匹配资料'],['尚未扫完','原有目录索引保留']],actions:['继续扫描','停止本次扫描']},
    '家庭来源保留操作，确认窗交代已完成和未完成部分如何处理。',editors);
  page('family-remove-folder',family,'移除家庭扫描目录',cloudList,'overlay',
    {title:'移除扫描目录',hint:'确定从「家庭 NAS」中移除目录「/纪录片」吗？',actions:['取消','移除']},
    {title:'移除这个扫描目录？',rows:[['所属来源','家庭 NAS'],['目录','/纪录片']],actions:['保留目录','移除目录']},
    '家庭来源保留操作，在同一视图内核对来源和目录两级信息。',editors);
  page('family-remove',family,'移除家庭共享来源',cloudList,'overlay',
    {title:'移除家庭共享媒体源',hint:'确定删除「家庭 NAS」吗？相关云端文件索引和凭据将被移除。',actions:['取消','删除']},
    {title:'删除家庭共享来源？',rows:[['对象','家庭 NAS'],['同步影响','移除其云端文件索引与凭据']],actions:['保留来源','删除家庭来源']},
    '家庭来源保留操作，突出云端影响及具体对象。',editors);

  page('server-mounts',retained,'服务端挂载源',serverMounts,'list',
    {title:'服务端挂载源',rows:[['服务器影库','服务器本地目录 · 128 个视频 · 126 个已匹配'],['家庭 NAS','SMB · 68 个视频 · 65 个已匹配']],actions:['全部扫描','添加挂载源','全量扫描']},
    {title:'服务器存储',rows:[['服务器影库','128 个视频 · 126 个已匹配'],['家庭 NAS','68 个视频 · 65 个已匹配']],actions:['添加服务器存储','扫描全部'],hint:'由服务器读取目录并更新索引。'},
    '代码保留此管理页，当前主界面未找到入口。强调服务器执行扫描和保存配置，区别于本机挂载。',editors);
  const serverTypes = [
    ['local','服务器本地目录',[['挂载名称','服务器影库'],['根目录路径','/media/films'],['启用','是']],[['名称','服务器影库'],['服务器上的路径','/media/films'],['状态','启用']]],
    ['smb','SMB',[['主机地址 / 端口','nas.example / 445'],['共享名','Media'],['用户名 / 域','家庭账号'],['密码','已保存在服务器']],[['SMB 地址','nas.example:445'],['共享目录','Media'],['登录身份','家庭账号'],['新密码','留空保留原凭据']]],
    ['webdav','WebDAV',[['服务器地址','https://nas.example/dav'],['根目录路径','/films'],['用户名 / 密码','家庭账号']],[['WebDAV 地址','https://nas.example/dav'],['服务器读取的根目录','/films'],['凭据','家庭账号']]],
    ['quark','夸克网盘',[['登录方式','PC 客户端'],['Cookie / PC 会话 JSON','已保存'],['启用','是']],[['网盘授权','使用夸克 App 扫码'],['会话信息','保存在服务端'],['状态','启用']]],
  ];
  for (const [id,label,original,revised] of serverTypes) {
    page('server-mount-'+id,retained,'服务端挂载 · '+label,serverMounts,'form',
      {title:'编辑挂载源',fields:original,actions:['测试连接','保存']},
      {title:'配置'+label,fields:revised,actions:['测试服务器连接','保存挂载']},
      '服务端挂载保留表单。所有路径与连接测试均以服务器的访问环境为准。',editors);
  }
  page('server-host-dir',retained,'浏览服务器目录',serverMounts,'files',
    {title:'浏览服务器目录',hint:'/media',rows:[['上一级','/'],['films','目录'],['documentary','目录']],actions:['取消','选择当前目录']},
    {title:'选择服务器上的文件夹',hint:'服务器 / media',rows:[['films','目录'],['documentary','目录']],actions:['上一级','使用 /media']},
    '仅用于保留的服务器本地挂载表单，面包屑标识服务器文件系统。',editors);
  page('server-quark-qr',retained,'服务端夸克授权',serverMounts,'qr',
    {title:'扫码登录',hint:'请使用夸克手机客户端扫描二维码。',actions:['取消']},
    {title:'为服务器授权夸克网盘',hint:'使用夸克 App 扫码，并在手机上确认。',rows:[['凭据用途','服务器挂载源']],actions:['取消授权']},
    '服务端挂载保留弹层，突出授权对象；二维码失效后可重试。',editors);
  page('server-external',retained,'服务端代理的外部媒体库',external,'list',
    {title:'外部 Emby / Jellyfin',rows:[['家庭 Emby','https://emby.example · 家庭账号'],['书房 Jellyfin','https://jellyfin.example · API Key']],actions:['添加外部服务器','编辑','移除']},
    {title:'服务器代理的媒体库',rows:[['家庭 Emby','启用 · 用户名密码登录'],['书房 Jellyfin','启用 · API Key']],actions:['添加外部服务器'],hint:'由 DSPLAY 服务器连接外部媒体库。'},
    '代码保留此页，当前主界面未找到入口。明确与本机直连的 Emby／Jellyfin 连接所处位置不同。',editors);
  page('server-external-edit',retained,'配置外部服务器代理',external,'form',
    {title:'编辑外部服务器',fields:[['服务器类型','Jellyfin'],['服务器地址','https://jellyfin.example'],['认证方式','API Key 密钥'],['用户 ID','可选'],['信任自签名 HTTPS 证书','关闭']],actions:['测试连接','保存']},
    {title:'连接外部 Jellyfin',fields:[['访问地址','https://jellyfin.example'],['认证方式','API Key 或用户名密码'],['凭据','留空保留已保存的密钥'],['高级设置','用户 ID 与证书']],actions:['由服务器测试','保存代理连接']},
    '外部服务器保留表单；按认证方式切换字段，说明连接测试由代理服务器发起。',editors);

  window.atlasPages.push(...pages);
})();
