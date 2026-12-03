// 每一项对应独立页面、具备独立任务的标签，或有内容的弹层。
// 竖线前后分别为行名与当前值。示例账号、设备和片名仅供视觉评审。
(() => {
  const all = ['phone', 'tablet', 'desktop', 'tv'];
  const handheld = ['phone', 'tablet'];
  const large = ['desktop', 'tv'];
  const noTV = ['phone', 'tablet', 'desktop'];
  const account = '账号与连接', prefs = '设置与外观', service = '第三方服务';
  const download = '下载与离线', remote = '跨设备遥控';
  const src = 'lib/screens/', widgets = 'lib/widgets/';
  const auth = src + 'auth/', profile = src + 'profile/', settings = src + 'settings/';
  const dl = src + 'downloads/', ctrl = src + 'companion_remote/mobile_remote_screen.dart';
  const remoteWidgets = widgets + 'companion_remote/';
  const entries = [];
  const items = (lines = []) => lines.map(line => {
    const split = line.indexOf('｜');
    return split < 0 ? [line, ''] : [line.slice(0, split), line.slice(split + 1)];
  });
  function screen(title, lines, actions, options = {}) {
    const {fields, ...rest} = options;
    return {title, rows: items(lines), ...(actions ? {actions} : {}), ...(fields ? {fields: items(fields)} : {}), ...rest};
  }
  function add(group, id, title, source, devices, kind, before, after, notes, overrides) {
    entries.push({group, id, title, source, devices, kind, before, after, notes,
      ...(overrides ? {overrides} : {})});
  }

  add(account, 'auth-entry', '首次进入', src + 'auth_screen.dart', all, 'choice',
    screen('TTPlay', ['进入本机媒体库｜添加媒体源、刮削和播放。', '登录并同步｜登录后在其他设备恢复片库和观看记录。'], ['进入本机媒体库', '登录并同步']),
    screen('从哪里开始观看？', ['在这台设备观看｜从本机文件或挂载的媒体源开始', '使用已有账号｜登录后接续收藏与观看记录'], ['进入本机媒体库', '登录 TTPlay']),
    '保持本机入口和账号入口并列。手机纵向排列，宽屏保留品牌与选择双栏。电视正常首启直接进入扫码页，恢复流程也可能进入本页。',
    {tv:{before:{hint:'恢复流程示例。正常首启见「设备扫码登录」。'},after:{hint:'按上下键选择模式，按确定进入。'}}});
  add(account, 'auth-device-qr', '设备扫码登录', auth+'device_login_screen.dart', large, 'qr',
    screen('扫码登录 TTPlay', ['二维码有效期｜02:41', '打开手机 TTPlay｜媒体库右上角头像 · 扫一扫登录'], ['使用账号密码登录']),
    screen('用手机登录这台设备', ['第一步｜手机 TTPlay 中打开「扫一扫登录」', '第二步｜核对设备后，在手机上确认', '二维码剩余｜2 分 41 秒'], ['使用账号密码登录']),
    '把扫码入口和手机确认拆成两个步骤，二维码过期时在原位刷新。桌面使用弹窗，电视全屏并保留跳过登录。',
    {tv:{before:{title:'用手机扫码',actions:['使用账号密码登录','跳过登录，进入本机媒体库']},after:{title:'用手机登录电视',actions:['使用账号密码登录','进入本机媒体库']}}});
  add(account, 'auth-password', '账号密码登录', auth+'self_hosted_login_screen.dart', all, 'form',
    screen('登录', [], ['登录'], {tabs:['登录','注册账号'],fields:['用户名｜请输入用户名','密码｜••••••••'],hint:'服务连接状态显示在表单上方'}),
    screen('登录 TTPlay', [], ['登录'], {tabs:['登录','注册账号'],fields:['账号｜输入用户名','密码｜输入登录密码'],hint:'登录后同步账号中的媒体记录。'}),
    '服务连接状态与输入错误分开呈现。桌面和电视可由扫码页切换密码，手机和平板直接使用登录表单。注册入口取决于服务器配置。');
  add(account, 'auth-register', '注册账号', auth+'self_hosted_login_screen.dart', all, 'form',
    screen('注册账号', [], ['注册并登录'], {tabs:['登录','注册账号'],fields:['用户名｜输入用户名','密码｜输入密码','邀请码（必填）｜由服务器提供']}),
    screen('创建 TTPlay 账号', [], ['注册并登录'], {fields:['账号名称｜为自己起一个用户名','登录密码｜输入密码','邀请码｜输入管理员提供的邀请码'],hint:'示例服务器已启用邀请注册。'}),
    '注册模式只在开放注册的服务器出现。把邀请码的要求放进字段标签，沿用现有注册后自动登录的动作。');
  add(account, 'auth-camera', '扫一扫登录', auth+'account_qr_screen.dart', handheld, 'qr',
    screen('扫描登录二维码', ['相机取景｜等待识别设备二维码'], ['从相册选择']),
    screen('扫一扫登录', ['取景框｜对准电视、电脑或网页上的 TTPlay 登录码','相册识别｜选择已保存的二维码'], ['从相册选择'], {hint:'识别成功后将显示待登录设备。'}),
    '取景框与白底登录码分开表达，相册入口固定在取景框下。需要已登录且具备授权密钥的账号。');
  add(account, 'auth-consent', '扫码授权确认', auth+'account_qr_screen.dart', handheld, 'choice',
    screen('确认设备登录', ['设备｜客厅电视 · Android TV','服务器｜家庭媒体库','登录账号｜小林'], ['确认授权登录','取消']),
    screen('允许客厅电视登录？', ['设备｜客厅电视 · Android TV','本次使用的账号｜小林','登录目标｜家庭媒体库'], ['确认登录','取消'],{hint:'请核对眼前设备上的请求。'}),
    '把设备名放进确认标题，保留目标服务器或网站与账号，确认按钮紧跟在核对信息后。');
  add(account, 'account-sync', '账号与同步', settings+'settings_screen.dart', all, 'overlay',
    screen('账号与同步', ['小林｜等待同步','待传个人记录｜3 条','待同步媒体源｜1 个'], ['立即同步','同步后退出','立即退出','取消']),
    screen('小林的同步状态', ['观看与收藏记录｜3 条待上传','媒体源｜1 个待同步','同步完成后退出｜先保存本次更改'], ['立即同步','同步后退出','立即退出']),
    '把原来一段文字中的两个待传数量拆成独立状态行。显示冲突、被拒记录或需要重新登录的提示取决于实际账号状态。');
  add(account, 'profile-switch', '切换个人档案', profile+'profile_switch_screen.dart', all, 'accounts',
    screen('切换个人档案', ['小林｜Jellyfin · 家庭影院','客厅｜本地档案'], ['添加个人档案']),
    screen('谁在观看？', ['小林｜当前使用 · 家庭影院','客厅｜本地档案'], ['添加个人档案'],{hint:'选择档案以恢复对应的媒体连接。'}),
    '把当前档案和它关联的服务器一起放在头像下，编辑、删除与链接操作随档案显示。');
  add(account, 'profile-add', '新建本地档案', profile+'add_local_profile_screen.dart', all, 'form',
    screen('新建个人档案', [], ['继续','取消'],{fields:['档案名称｜例如：家庭']}),
    screen('为谁创建档案？', [], ['继续添加连接','取消'], {fields:['档案名称｜例如「客厅」'],hint:'下一步可以添加服务器，也可以使用其他档案已有的连接。'}),
    '把继续按钮命名为实际的下一步，让用户在命名前知道接下来将选择连接。');
  add(account, 'profile-detail', '档案详情', profile+'profile_detail_screen.dart', all, 'settings',
    screen('小林', ['档案名称｜小林','连接｜家庭影院 · Jellyfin','默认连接｜家庭影院'], ['保存','添加','删除个人档案']),
    screen('小林的档案', ['显示名称｜小林','家庭影院｜Jellyfin · 默认连接','连接管理｜添加连接或更改默认项'], ['保存名称','添加连接','删除档案']),
    '把更名与管理连接分区。删除放在末尾，仅按当前档案类型和权限提供可用操作。');
  add(account, 'server-connections', '服务器连接管理', profile+'profile_detail_screen.dart', all, 'list',
    screen('服务器连接', ['家庭影院｜Jellyfin · 小林','动画库｜Emby · 小林'], ['添加媒体服务器']),
    screen('已连接的服务器', ['家庭影院｜默认 · Jellyfin','动画库｜Emby'], ['添加服务器'],{hint:'在单个连接中编辑地址、更换默认项或移除。'}),
    '保留只显示媒体服务器的独立管理入口，用默认标记区分首选连接。服务清单随活动档案变化。');
  add(account, 'server-picker', '添加服务器连接', settings+'add_connection_screen.dart', all, 'choice',
    screen('添加连接', ['连接 Jellyfin｜添加现有服务器','连接 Emby｜添加现有服务器','从其他档案借用｜使用已保存的连接']),
    screen('选择连接方式', ['Jellyfin｜输入地址或发现局域网服务器','Emby｜连接已有 Emby 媒体库','使用已有连接｜从其他档案中选择']),
    '按服务类型选择。第三项仅从指定档案的完整连接入口提供；仅媒体源模式会列出待恢复的连接。');
  add(account, 'server-borrow', '借用其他档案连接', profile+'borrow_connection_screen.dart', all, 'list',
    screen('添加到客厅', ['家庭影院｜来自「小林」 · Jellyfin','动画库｜来自「小林」 · Emby'], ['添加']),
    screen('为客厅选择已有连接', ['家庭影院｜Jellyfin · 来源档案 小林','动画库｜Emby · 来源档案 小林'], ['添加选中连接']),
    '明确目标档案、来源档案和服务器三者；没有可借用的连接时，保留返回新增服务器的入口。');
  add(account, 'server-discovery', '查找 Jellyfin／Emby', settings+'add_jellyfin_screen.dart', all, 'form',
    screen('添加 Jellyfin', ['发现的服务器｜家庭影院'], ['查找服务器'], {fields:['服务器地址｜https://media.example.com']}),
    screen('连接到 Jellyfin', ['同一网络中的服务器｜家庭影院 · Jellyfin'], ['检查服务器地址'], {fields:['服务器地址｜https://media.example.com'],hint:'选中附近服务器或手动输入地址后，继续验证账号。'}),
    '把手动地址与局域网发现收在同一步。Emby 使用同一布局和自己的协议名称。');
  add(account, 'server-signin', '媒体服务器身份验证', settings+'add_jellyfin_screen.dart', all, 'form',
    screen('添加 Jellyfin', ['家庭影院｜更改服务器'], ['登录','使用 Quick Connect'], {fields:['用户名｜小林','密码｜••••••••']}),
    screen('登录家庭影院', ['服务器｜Jellyfin · 更换'], ['登录','使用快速连接'], {fields:['用户名｜输入服务器账号','密码｜输入密码'],hint:'快速连接取决于服务器能力。'}),
    '将已验证的服务器保持可见，使用户知道凭据要交给谁。可用登录方式随服务端实现变化。');
  add(account, 'server-quickconnect', 'Jellyfin 快速连接', widgets+'quick_connect_code_panel.dart', all, 'choice',
    screen('Quick Connect', ['连接码｜482 719','授权状态｜等待授权'], ['取消']),
    screen('在 Jellyfin 中输入连接码', ['本次连接码｜482 719','下一步｜在已经登录的 Jellyfin 中批准连接'], ['取消等待'],{hero:'482 719'}),
    '六位示例码分组显示，授权指引紧邻码面；Jellyfin 开启 Quick Connect 时可从密码页进入。');
  add(account, 'server-edit', '编辑服务器地址', settings+'edit_jellyfin_connection_screen.dart', all, 'form',
    screen('编辑 Jellyfin 连接', [], ['保存'], {fields:['服务器地址｜https://media.example.com'], hint:'编辑家庭影院用于连接的地址。'}),
    screen('家庭影院的连接地址', [], ['保存地址'], {fields:['可用地址｜https://media.example.com'],hint:'每行填写一个地址，保留可用的备用地址。'}),
    '突出多行地址输入，提交动作聚焦在地址修改，标题依当前 Jellyfin 或 Emby 连接而定。');
  add(account, 'phone-servers', '服务器列表', src+'phone/phone_servers_screen.dart', ['phone'], 'list',
    screen('服务器', ['家庭影院｜Jellyfin · 2 个媒体库','动画库｜Emby · 1 个媒体库'], ['添加媒体服务器','管理连接']),
    screen('我的服务器', ['家庭影院｜Jellyfin · 电影、电视剧','动画库｜Emby · 动画'], ['添加服务器','管理连接']),
    '手机底部「服务器」入口的卡片保留连接类型和库数量，把连接管理放进标题栏。');
  add(account, 'phone-server-libraries', '单服务器媒体库', src+'phone/phone_servers_screen.dart', ['phone'], 'grid',
    screen('家庭影院', ['电影｜流浪地球 2','电影｜长安三万里','电影｜飞驰人生'], ['浏览选项'],{tabs:['推荐','浏览','合集','类型'],sections:['电影 · 电视剧']}),
    screen('家庭影院 · 电影', ['流浪地球 2｜电影','长安三万里｜电影','飞驰人生｜电影'], ['选择媒体库','筛选'],{tabs:['推荐','浏览','合集','类型'],sections:['正在浏览「电影」']}),
    '将当前服务器与媒体库名放在同一标题内，减轻两层标签的识别负担。播放列表等标签按所选库能力出现。');

  add(prefs, 'settings-hub', '设置总览', settings+'settings_screen.dart', all, 'settings',
    screen('设置', ['小林｜账号与同步','常规｜语言与启动','外观｜媒体卡片与主题','视频播放｜播放器与画面','媒体源｜挂载、服务器和 IPTV','局域网设备｜配对与同步','高级｜日志及诊断']),
    screen('设置', ['小林｜账号与同步','播放与字幕｜画面、字幕、音轨','媒体源与资料库｜挂载、服务器、刮削','外观与启动｜主题、显示密度、首页','下载与设备｜离线内容及局域网','系统与诊断｜备份、日志、关于']),
    '以看片、管理内容、维护设备的使用任务分组，保留服务、账号偏好和下载等条件入口。手机现有设置使用独立的紧凑分组。',
    {phone:{before:{rows:items(['小林｜账号与同步','常规与外观｜常规、外观','媒体与播放｜刮削、视频播放及字幕','下载与设备｜下载、局域网设备','系统｜日志、备份及关于'])}}});
  add(prefs, 'general-settings', '常规设置', settings+'general_settings_screen.dart', all, 'settings',
    screen('常规', ['界面语言｜简体中文','启动页面｜首页'], null, {sections:['语言与地区','启动']}),
    screen('语言与启动', ['界面语言｜简体中文','打开应用时进入｜首页']),
    '语言与默认启动页直接显示当前选择。Android 和桌面可强制电视模式；桌面另有启动时全屏选项。',
    {desktop:{before:{rows:items(['界面语言｜简体中文','启动页面｜首页','强制电视模式｜关闭','启动时全屏｜关闭'])},after:{rows:items(['界面语言｜简体中文','打开应用时进入｜首页','以电视布局启动｜关闭','启动时全屏｜关闭'])}}});
  add(prefs, 'appearance-settings', '外观设置', settings+'appearance_settings_screen.dart', all, 'settings',
    screen('外观', ['主题｜深色','视图模式｜网格','卡片密度｜标准','网格间距｜标准','剧集海报｜横向','隐藏剧透｜关闭']),
    screen('外观与卡片', ['主题｜深色','卡片布局｜网格 · 标准密度','卡片间距｜标准','剧集封面｜横向','隐藏剧透｜关闭'],null,{sections:['显示','媒体库与卡片']}),
    '将影响同一排海报的布局、间距和密度放在一起。平台能力决定应用图标、季海报或视觉效果设置的可见性。');
  add(prefs, 'theme-picker', '选择主题', settings+'theme_settings_screen.dart', all, 'choice',
    screen('主题', ['跟随系统｜随系统切换','浅色｜明亮背景','深色｜当前','OLED｜纯黑背景']),
    screen('选择界面主题', ['跟随系统｜自动切换','浅色｜明亮背景','深色｜已选','OLED 纯黑｜纯黑背景'],null,{hint:'主题行中并排预览背景、文字与强调色。'}),
    '每个选项使用色样和选中标记。支持者主题和自定义编辑入口按发行版本及权益出现。');
  add(prefs, 'theme-editor', '自定义主题编辑', settings+'custom_theme_editor_screen.dart', all, 'form',
    screen('自定义主题', ['从主题开始｜深色','颜色｜背景、表面、强调色','色相／饱和度／亮度｜当前颜色'], ['重置','取消','保存'],{fields:['强调色｜#8BC8EB']}),
    screen('编辑自定义主题', ['预览｜媒体卡片、文字和播放按钮','当前颜色｜强调色','微调｜色相、饱和度、亮度与透明度'], ['保存主题','取消'],{fields:['颜色值｜#8BC8EB']}),
    '把预览和当前编辑的色位并排关联，底部保留保存与放弃入口。仅启用相应权益的构建展示。');
  add(prefs, 'app-icons', '应用图标', settings+'app_icon_setting.dart', ['phone','tablet','tv'], 'choice',
    screen('应用图标', ['默认｜已选择','纸张｜备用图标','霓虹｜备用图标','海洋｜备用图标']),
    screen('选择应用图标', ['默认｜当前使用','纸张｜浅色','霓虹｜高对比','海洋｜冷色'],null,{hint:'选择图标后由设备系统应用。'}),
    '以图标预览和勾选态表达当前选择。需系统支持替换图标，且当前构建提供相应权益。');
  add(prefs, 'supporter-sheet', '支持者权益', widgets+'supporter_sheet.dart', ['phone','tablet','tv'], 'overlay',
    screen('支持者', ['预设主题｜额外主题色','自定义主题｜编辑配色','应用图标｜切换图标'], ['购买','恢复购买']),
    screen('支持 TTPlay', ['预设主题｜选择更多外观','自定义主题｜编辑你的专属配色','备用图标｜更换设备上的 TTPlay 图标'], ['一次性购买','恢复购买']),
    '将一次购买所含的权益列在购买区域之前。此商店购买面板仅在支持内购的发行构建出现。');
  add(prefs, 'playback-settings', '视频播放设置', settings+'playback_settings_screen.dart', all, 'settings',
    screen('视频播放', ['播放器｜外部播放器与自定义配置','视频与显示｜画面设置','音频｜音量与输出','画质｜本地偏好','字幕｜字幕样式','快进与时间｜跳转步长','自动播放与跳过｜下一集']),
    screen('播放偏好', ['画面与音质｜画质、显示和音频输出','字幕与音轨｜字幕样式和轨道选择','续播与跳转｜快进步长、续播回退','连播与片头｜自动下一集与跳过','播放器和高级｜外部播放器、mpv 配置']),
    '把追剧高频的续播、连播和字幕提前。触屏手势、硬件与刷新率设置仍由操作系统和播放后端决定。');
  add(prefs, 'subtitle-style', '字幕样式', settings+'subtitle_styling_screen.dart', all, 'settings',
    screen('字幕样式', ['文字大小｜42','文字颜色｜白色','字幕位置｜底部','描边大小｜2','背景透明度｜0%'],null,{sections:['文字','描边','背景']}),
    screen('字幕样式', ['字号｜42','文本颜色｜白色','位置｜底部','描边｜黑色 · 2','背景｜透明'],null,{hero:'我们终于，看见了星星。',hint:'示例字幕随当前样式预览。'}),
    '在调节区上方展示中文字幕预览，将描边与背景分别成组；渲染分辨率等项目按平台显示。');
  add(prefs, 'external-player', '外部播放器', settings+'external_player_screen.dart', all, 'choice',
    screen('外部播放器', ['使用外部播放器｜已启用','系统默认｜已选','自定义播放器｜尚未添加'], ['添加自定义播放器']),
    screen('选择外部播放器', ['外部播放｜已启用','系统默认播放器｜当前使用','自定义播放器｜尚未添加'], ['添加播放器']),
    '先显示总开关，再显示当前选择和添加入口。系统可用播放器按设备能力列出。');
  add(prefs, 'external-player-add', '添加自定义播放器', settings+'external_player_screen.dart', all, 'form',
    screen('添加自定义播放器', [], ['取消','保存'], {fields:['播放器名称｜本地播放器','URL 方案｜myplayer://play?url=']}),
    screen('添加播放器', [], ['保存播放器','取消'], {fields:['显示名称｜本地播放器','打开方式｜URL 方案','调用地址｜myplayer://play?url='],hint:'Android 还可填写包名，桌面端可按平台指定命令。'}),
    '把协议、包名或命令等调用方式与对应的输入提示放在一起，减少跨平台配置时的误填。');
  add(prefs, 'mpv-config', 'mpv 自定义配置', settings+'mpv_config_screen.dart', all, 'code',
    screen('mpv 配置', ['配置内容｜scale=lanczos','预设｜影院'], ['保存为预设'],{hint:'每行一个选项。'}),
    screen('mpv 高级配置', ['01｜scale=lanczos','当前预设｜影院','预设管理｜载入或删除已存配置'], ['另存为预设']),
    '用行号帮助识别配置项；电视沿用逐行增删与遥控器输入，其他端保留连续文本编辑。',
    {tv:{before:{actions:['添加行','保存为预设']},after:{actions:['添加配置行','另存为预设']}}});
  add(prefs, 'keyboard-map', '键盘快捷键', settings+'keyboard_shortcuts_screen.dart', ['desktop'], 'list',
    screen('键盘快捷键', ['播放／暂停｜Space','快进｜→','快退｜←'], ['重置']),
    screen('播放器快捷键', ['播放／暂停｜空格','向前跳转｜右方向键','向后跳转｜左方向键'], ['恢复默认'],{hint:'点选一项后录制新的组合键。'}),
    '在桌面成对显示中文动作名与当前按键。按键录制由单独的对话框承接。');
  add(prefs, 'keyboard-record', '录制快捷键', settings+'hotkey_recorder_widget.dart', ['desktop'], 'overlay',
    screen('设置快捷键：播放／暂停', ['当前按键｜Space','新快捷键｜等待按键'], ['取消','保存']),
    screen('为播放／暂停录制按键', ['当前快捷键｜空格','刚刚按下｜Ctrl + Space'], ['保存快捷键','取消'],{hint:'录制结果先展示，确认后保存。'}),
    '突出即将保存的实际组合键，明确区分当前快捷键和新录制的按键。');
  add(prefs, 'library-management', '管理媒体库', widgets+'library_management_sheet.dart', all, 'list',
    screen('管理媒体库', ['电影｜家庭影院','电视剧｜家庭影院','动画｜动画库'], ['扫描','刷新元数据']),
    screen('管理媒体库', ['电影｜家庭影院 · 已显示','电视剧｜家庭影院 · 已显示','动画｜动画库 · 已隐藏'], ['管理所选媒体库']),
    '把显示状态与来源服务器放进同一行，扫描、刷新元数据等操作留在对应库的菜单；操作能力随服务器变化。');
  add(prefs, 'about-app', '关于 TTPlay', settings+'about_screen.dart', all, 'detail',
    screen('关于', ['TTPlay｜版本信息','开源许可｜查看依赖组件的许可'], ['开源许可']),
    screen('关于 TTPlay', ['应用版本｜见当前安装版本','开源组件｜依赖库与许可证'], ['查看开源许可'],{hero:'TTPlay'}),
    '品牌、版本和开源许可使用一列清晰层级；版本号由安装包读取。');
  add(prefs, 'license-index', '开源许可清单', settings+'licenses_screen.dart', all, 'list',
    screen('开源许可', ['collection｜许可条目','flutter｜许可条目','provider｜许可条目']),
    screen('开源组件', ['collection｜查看许可文本','flutter｜查看许可文本','provider｜查看许可文本'],null,{hint:'按组件名排列，同一组件的多条声明合并呈现。'}),
    '保持组件的原始英文名，让开发者可以逐项核对对应声明。具体清单由当前构建生成。');
  add(prefs, 'license-detail', '组件许可正文', settings+'licenses_screen.dart', all, 'detail',
    screen('flutter', ['许可声明｜版权及使用条件','正文｜Redistribution and use in source and binary forms…']),
    screen('flutter', ['版权与许可｜Flutter Authors','使用条件｜Redistribution and use in source and binary forms…'],null,{sections:['许可正文']}),
    '在宽屏中限制正文行宽，保留许可证的原文与段落；图册只展示阅读排版的节选。');
  add(prefs, 'diagnostic-logs', '诊断日志', settings+'logs_screen.dart', all, 'log',
    screen('日志', ['20:41:02 INFO｜播放会话已开始','20:41:04 INFO｜媒体加载完成','20:41:05 WARN｜网络缓冲'], ['刷新','上传日志','复制','清空']),
    screen('诊断日志', ['20:41:02 · 信息｜播放会话已开始','20:41:04 · 信息｜媒体加载完成','20:41:05 · 警告｜网络缓冲'], ['刷新','复制日志','上传','清空']),
    '分列展示时间、级别和消息，便于复制与定位。清空记录与日常查看操作区分放置。');
  add(prefs, 'logs-uploaded', '日志上传结果', settings+'logs_screen.dart', all, 'overlay',
    screen('日志已上传', ['日志 ID｜demo-48af'], ['复制','关闭']),
    screen('日志已上传', ['反馈时附上日志编号｜demo-48af'], ['复制编号','完成']),
    '把服务端返回的编号和复制按钮放在一处。图册使用虚构编号。');
  add(prefs, 'backup-import', '导入设置确认', settings+'settings_screen.dart', noTV, 'overlay',
    screen('导入设置', ['导入备份｜替换现有设置'], ['取消','导入设置']),
    screen('从备份恢复设置？', ['目标｜当前档案的设置','下一步｜选择之前导出的设置文件'], ['继续选择文件','取消']),
    '先解释恢复的对象，再进入系统文件选择器。Android TV 与 tvOS 隐藏备份入口。');
  add(prefs, 'settings-reset', '重置应用设置', settings+'settings_screen.dart', all, 'overlay',
    screen('重置设置', ['恢复默认｜确认重置应用设置？'], ['取消','重置']),
    screen('恢复默认设置？', ['此次操作｜将应用设置恢复为默认值'], ['取消','确认重置']),
    '单独呈现重置范围，保留明确的取消按钮，并区别于只清理图片缓存的动作。');
  add(prefs, 'image-cache', '清理图片缓存', settings+'settings_screen.dart', all, 'overlay',
    screen('清除图片缓存', ['图片缓存｜清除本机缓存的图片'], ['取消','清除']),
    screen('清理本机图片缓存？', ['清理内容｜此前浏览过的封面与背景缓存'], ['清理缓存','取消']),
    '给清理目标加上本机和图片限定，使它与重置应用设置的范围容易辨认。');

  add(service, 'account-pref-targets', '选择服务器账号偏好', settings+'account_preferences_screen.dart', all, 'accounts',
    screen('账号偏好', ['家庭影院｜小林 · Jellyfin','家庭共享｜小林 · Plex']),
    screen('选择要修改的账号', ['家庭影院｜Jellyfin · 小林','家庭共享｜Plex · 小林'],null,{hint:'每个账号在自己的媒体服务器上保存偏好。'}),
    '多个服务器账号时先明确设置对象；单一账号直接进入偏好正文，没有可用账号时展示空状态。');
  add(service, 'account-pref-detail', '服务器账号偏好', settings+'account_preferences_detail_screen.dart', all, 'settings',
    screen('家庭影院 · 小林', ['首选音频语言｜中文','首选字幕语言｜中文','字幕模式｜自动','显示缺失的剧集｜关闭']),
    screen('小林的服务器偏好', ['默认音轨语言｜中文','默认字幕语言｜中文','字幕显示｜自动','媒体库显示｜隐藏缺失剧集'],null,{hint:'此处修改将保存到家庭影院。'}),
    '固定账号和目标服务器，先显示音轨、字幕，再显示资料库和个人媒体选项。每项只在后端支持时出现。');
  add(service, 'services-index', '第三方服务', settings+'services_settings_screen.dart', all, 'list',
    screen('服务', ['Trakt｜已连接为小林','MyAnimeList｜未连接','AniList｜未连接','Simkl｜未连接','MDBList｜未连接','Seerr｜未连接']),
    screen('第三方服务', ['Trakt｜已连接 · 小林','MyAnimeList｜未连接','AniList｜未连接','Simkl｜未连接','MDBList｜未连接','Seerr｜未连接']),
    '把账号与连接状态固定在一侧。仅在已有服务器连接时出现服务入口，桌面可按集成能力显示 Discord 状态开关。');
  add(service, 'trakt-account', 'Trakt 账号', settings+'trakt_settings_screen.dart', all, 'settings',
    screen('Trakt', ['小林｜已连接','播放记录上报｜开启','已看状态同步｜开启','媒体库过滤｜所有媒体库'], ['断开连接']),
    screen('Trakt 同步设置', ['账号｜小林 · 已连接','播放时上报进度｜开启','同步已看状态｜开启','参与同步的媒体库｜所有媒体库'], ['断开 Trakt']),
    '给播放中上报和完播后同步分别命名。更改媒体库范围的入口与两个开关放在同一组。');
  [
    ['mal-account','MyAnimeList','动画档案'],
    ['anilist-account','AniList','动画档案'],
    ['simkl-account','Simkl','影视记录'],
    ['mdblist-account','MDBList','观看记录']
  ].forEach(([id, name, context]) => {
    const current = ['小林｜已连接','播放记录上报｜开启','媒体库过滤｜所有媒体库'];
    const proposed = ['已连接账号｜小林','播放时上报进度｜开启','参与上报的媒体库｜所有媒体库'];
    if (name === 'Simkl') {
      current.push('重新连接｜旧版授权');
      proposed.push('更新旧版授权｜重新连接');
    }
    add(service, id, name+' 账号', settings+'tracker_settings_screen.dart', all, 'settings',
      screen(name,current,['断开连接']),screen(name+' · '+context,proposed,['断开 '+name]),
      '显示 '+name+' 的上报开关、作用范围和解绑动作。'+(name==='Simkl'?'重新连接提示仅在使用旧版授权时出现。':'该页与其他追踪服务共享界面实现，账号与过滤设置分别保存。'));
  });
  add(service, 'tracker-filter', '追踪服务的媒体库范围', settings+'tracker_library_filter_screen.dart', all, 'choice',
    screen('媒体库过滤', ['电影｜已选','电视剧｜未选','动画｜未选'],null,{tabs:['黑名单','白名单'],sections:['家庭影院']}),
    screen('选择参与同步的媒体库', ['电影｜已勾选','电视剧｜未勾选','动画｜未勾选'],null,{tabs:['排除选中媒体库','仅同步选中媒体库'],sections:['家庭影院']}),
    '用动作解释黑名单和白名单，清单按服务器分组，明确同名媒体库属于哪个来源。');
  add(service, 'tracker-device-code', '追踪服务设备码授权', widgets+'device_code_dialog.dart', all, 'qr',
    screen('连接 Trakt', ['授权码｜ABCD 1234','验证地址｜服务授权页面','等待授权｜请在浏览器中继续'], ['打开浏览器','复制代码','取消']),
    screen('授权连接 Trakt', ['第一步｜扫码或打开服务授权页面','第二步｜输入示例码 ABCD 1234','状态｜等待确认'], ['打开授权页','复制授权码','取消']),
    'Trakt、Simkl、MDBList 共用设备码样式。保留二维码、手工码与浏览器入口，使电视用户也能完成授权。');
  add(service, 'tracker-browser', '第三方网页授权', widgets+'oauth_proxy_dialog.dart', all, 'qr',
    screen('连接 AniList', ['授权地址｜使用浏览器打开','状态｜等待授权'], ['打开浏览器','取消']),
    screen('在网页完成 AniList 授权', ['手机｜扫描二维码打开授权页','本机｜也可以直接打开浏览器','等待完成｜授权后自动返回'], ['打开授权页','取消']),
    'AniList 与 MyAnimeList 的网页授权仅展示授权链接；当服务要求输入设备码时使用另一种登录面板。');
  add(service, 'seerr-connect', '连接 Seerr 实例', settings+'seerr_connect_screen.dart', all, 'form',
    screen('连接 Seerr', [], ['检查服务器'], {fields:['服务器地址｜https://seerr.example.com']}),
    screen('连接到你的 Seerr', [], ['验证服务器'],{fields:['Seerr 服务地址｜https://seerr.example.com'],hint:'验证成功后将列出此实例支持的登录方式。'}),
    '先验证实例再显示账号类型，避免用户填写错服务的密码。');
  add(service, 'seerr-method', 'Seerr 登录方式', settings+'seerr_connect_screen.dart', all, 'choice',
    screen('连接 Seerr', ['通过 Jellyfin 登录｜服务器账号','通过本地账号登录｜Seerr 账号']),
    screen('如何登录此 Seerr 实例？', ['Jellyfin｜使用家庭影院的账号','Seerr 本地账号｜使用此实例创建的账号']),
    '根据实例返回的能力展示 Plex、Jellyfin、Emby 或本地方式，明确身份来源。图中为 Jellyfin 实例。');
  add(service, 'seerr-password', 'Seerr 账号登录', settings+'seerr_connect_screen.dart', all, 'form',
    screen('连接 Seerr', [], ['登录'], {fields:['用户名／邮箱｜小林','密码｜••••••••']}),
    screen('使用 Seerr 本地账号登录', ['登录目标｜家庭点播 · Seerr'], ['登录'],{fields:['邮箱｜输入实例账号的邮箱','密码｜输入密码']}),
    '把登录方法写进表单标题。Jellyfin 与 Emby 凭据沿用同类布局，快速连接只在受支持的 Jellyfin 服务上出现。');
  add(service, 'seerr-account', 'Seerr 账号与实例', settings+'seerr_settings_screen.dart', all, 'settings',
    screen('Seerr', ['已连接为小林｜Jellyfin','家庭点播｜https://seerr.example.com'], ['断开连接']),
    screen('Seerr 连接详情', ['实例｜家庭点播','服务地址｜https://seerr.example.com','登录方式｜Jellyfin · 小林'], ['断开 Seerr']),
    '分别显示实例名称、地址和登录账号，让同一家庭中有多套服务的用户能核对目标。');

  const dlTabs=['管理','电视剧','电影','音乐'];
  const tvDl={tv:{before:{hint:'Android TV 示例。Apple TV 没有下载入口。'},after:{hint:'使用遥控器选择媒体。此项适用于 Android TV。'}}};
  add(download, 'downloads-queue', '下载管理', dl+'downloads_screen.dart', all, 'queue',
    screen('下载', ['漫长的季节｜第 1 季 · 2 项','第 03 集｜正在下载 62%','第 04 集｜等待下载','长安三万里｜已完成'], ['重试失败任务','同步规则'],{tabs:dlTabs}),
    screen('下载管理', ['漫长的季节 · 第 03 集｜下载中 · 62%','漫长的季节 · 第 04 集｜等待下载','长安三万里｜可离线观看'], ['同步规则','重试失败任务'],{tabs:dlTabs,sections:['进行中','已完成']}),
    '管理页以可展开的剧、季、专辑任务树为基础。把进度、可观看状态与暂停、重试等操作对应到具体项目；重试全部仅在有失败项时出现。',tvDl);
  add(download, 'downloads-shows', '已下载电视剧', dl+'downloads_screen.dart', all, 'grid',
    screen('电视剧', ['漫长的季节｜第 1 季','我在他乡挺好的｜第 1 季','繁花｜第 1 季'], ['分组','筛选','排序'],{tabs:dlTabs}),
    screen('离线剧集', ['漫长的季节｜第 1 季 · 3 集','我在他乡挺好的｜第 1 季 · 2 集','繁花｜第 1 季 · 5 集'], ['按剧集分组','筛选'],{tabs:dlTabs}),
    '海报下面同时显示季与可用集数；保留按剧、季、单集、合集或媒体库分组。手机和平板从选项面板进入筛选，桌面和电视显示筛选条。',tvDl);
  add(download, 'downloads-films', '已下载电影', dl+'downloads_screen.dart', all, 'grid',
    screen('电影', ['长安三万里｜电影','流浪地球 2｜电影','宇宙探索编辑部｜电影'], ['分组','筛选','排序'],{tabs:dlTabs}),
    screen('离线电影', ['长安三万里｜可离线观看','流浪地球 2｜可离线观看','宇宙探索编辑部｜可离线观看'], ['按影片分组','筛选'],{tabs:dlTabs}),
    '保留电影、合集或媒体库分组，用完整片名和本地可播状态帮助选片。',tvDl);
  add(download, 'downloads-music', '已下载音乐', dl+'downloads_screen.dart', all, 'music',
    screen('音乐', ['城市夜航｜1 张专辑','晚风｜03:42','午夜列车｜04:16'], ['分组','筛选','排序'],{tabs:dlTabs}),
    screen('离线音乐', ['城市夜航｜专辑 · 2 首已下载','晚风｜03:42','午夜列车｜04:16'], ['播放专辑','更改分组'],{tabs:dlTabs}),
    '将曲目归属的专辑与时长对齐；支持专辑、曲目和媒体库分组，保留现有本地播放入口。',tvDl);
  add(download, 'downloads-options', '下载内容浏览选项', dl+'downloads_options.dart', all, 'choice',
    screen('选项', ['分组｜剧集','筛选｜未观看','排序｜标题']),
    screen('整理离线内容', ['分组方式｜按剧集','显示范围｜未观看','排序方式｜标题'],null,{hint:'此处以电视剧标签为例。'}),
    '触屏通过选项面板逐项选择，桌面和电视通过筛选条打开对应选项。不同内容标签有自己的分组维度。',
    {desktop:{before:{title:'电视剧 · 浏览选项',tabs:['分组','筛选','排序']},after:{tabs:['按剧集','未观看','按标题']}},tv:{before:{title:'电视剧 · 浏览选项',tabs:['分组','筛选','排序'],hint:'Android TV'},after:{tabs:['按剧集','未观看','按标题'],hint:'Android TV 遥控器选择'}}});
  add(download, 'downloads-rules', '自动同步规则', dl+'sync_rules_screen.dart', all, 'settings',
    screen('活动同步规则', ['漫长的季节｜保留 3 集未观看 · 家庭影院','电影清单｜同步所有项目 · 家庭影院'], ['启用／停用','删除规则']),
    screen('自动下载规则', ['漫长的季节｜只保留 3 集未看 · 已启用','电影清单｜同步全部 · 已暂停'], ['管理规则'],{hint:'家庭影院 · 服务器可用'}),
    '逐项展示保留数量、规则是否启用和来源服务器状态。触屏支持侧滑删除，遥控与键盘保留可聚焦按钮。',tvDl);
  add(download, 'download-location', '下载保存位置', settings+'settings_screen.dart', ['phone','tablet','desktop','tv'], 'overlay',
    screen('下载', ['当前路径｜应用默认目录'], ['选择文件夹','恢复默认','取消']),
    screen('选择下载位置', ['当前保存到｜应用默认目录'], ['选择文件夹','使用默认目录','取消']),
    '把当前路径移到选择动作之前。iOS、iPadOS 和 tvOS 隐藏此入口；Android 调用系统目录选择器，Android TV 还取决于系统是否提供选择器。');
  add(download, 'download-background', '后台下载诊断', widgets+'background_download_warning_banner.dart', handheld, 'overlay',
    screen('后台下载受限', ['系统状态｜应用受到后台活动限制','排查提示｜在系统设置中检查电池限制'], ['打开设置','仍然下载']),
    screen('允许下载在后台继续', ['检测结果｜系统限制后台活动','处理方式｜前往系统设置调整电池策略'], ['打开系统设置','仍然下载']),
    '仅针对 Android 手机和平板，在诊断发现受限时说明具体原因。下载前拦截时另提供继续下载。');
  add(download, 'download-range', '选择下载剧集范围', 'lib/utils/download_utils.dart', all, 'choice',
    screen('立即下载', ['全部剧集｜整季或整部剧','仅未观看｜所有未看剧集','接下来 5 集未观看｜从未看处开始','接下来 10 集未观看｜从未看处开始','自定义数量｜输入集数'], null,{sections:['包括特别篇']}),
    screen('下载哪些剧集？', ['所有剧集｜下载所选范围的全部内容','只下载未看｜所有未看的剧集','接下来 5 集｜未观看','接下来 10 集｜未观看','指定数量｜自行填写集数'],null,{sections:['特别篇 · 已包含']}),
    '把全部、未看和固定数量三种范围明确区分。特别篇开关仅在整剧出现，已下载时还可删除。',tvDl);
  add(download, 'download-how-many', '自定义下载集数', 'lib/utils/download_utils.dart', all, 'form',
    screen('下载多少集？', [], ['确定','取消'],{fields:['集数｜3']}),
    screen('指定未看集数', [], ['使用此数量','取消'], {fields:['要下载的集数｜3'],hint:'从下一集未看剧集开始。'}),
    '把计量单位和用途放在数量旁；首次下载接受正整数，调整现有规则时按原有规则处理零值。',tvDl);
  add(download, 'download-sync-method', '选择下载与同步方式', 'lib/utils/download_utils.dart', all, 'choice',
    screen('立即下载', ['下载一次｜单次任务','保持同步｜自动同步']),
    screen('下载完成后怎么处理？', ['只下载这一次｜仅处理本次所选内容','以后也保持同步｜按选定范围自动补充内容']),
    '解释两种选择对后续下载的影响；保持同步后，可在下载页的规则清单中管理。',tvDl);
  add(download, 'download-version', '选择下载文件版本', 'lib/utils/download_version_utils.dart', all, 'choice',
    screen('选择版本', ['2160p｜HEVC · MKV','1080p｜H.264 · MP4']),
    screen('要保存哪个版本？', ['4K 版本｜2160p · HEVC · MKV','高清版本｜1080p · H.264 · MP4']),
    '只有同一媒体有多个版本时才需要选择；批量下载的个别剧集没有相同版本时，会再次显示该集的候选文件。',tvDl);
  add(download, 'download-rule-remove', '移除下载同步规则', 'lib/utils/download_utils.dart', all, 'overlay',
    screen('移除同步规则', ['电影清单｜移除这条规则？','删除规则下载的内容｜关闭'], ['移除规则','取消']),
    screen('停止自动下载电影清单？', ['同步规则｜将停止自动添加内容','同时删除已下载的项目｜关闭'], ['移除规则','取消']),
    '列表规则将是否删除已下载内容独立为开关；剧集规则按现有行为只移除规则。',tvDl);

  add(remote, 'remote-device-menu', '在线遥控设备', remoteWidgets+'remote_device_menu.dart', all, 'list',
    screen('远程设备', ['客厅电视｜漫长的季节 · 第 03 集','书房电脑｜空闲'], ['发现与配对']),
    screen('家中在线的设备', ['客厅电视｜正在播放 · 漫长的季节 第 03 集','书房电脑｜在线 · 空闲'], ['发现与配对'],{hint:'选择设备进入遥控，也可以直接切换播放或暂停。'}),
    '在设备名下一起显示片名、集数与播放状态，让用户先辨认选中的屏幕。');
  add(remote, 'remote-handoff', '选择远程播放设备', remoteWidgets+'remote_device_menu.dart', all, 'choice',
    screen('选择远程设备', ['客厅电视｜Android TV · 当前在线','书房电脑｜Windows · 当前在线']),
    screen('在哪台设备播放？', ['客厅电视｜客厅 · 正在播放','书房电脑｜书房 · 空闲'],null,{hint:'选中目标后，将使用现有远程播放流程。'}),
    '选设备播放的菜单和状态菜单分开呈现；用户选中的设备将接收当前媒体。');
  add(remote, 'remote-discover', '发现与配对', remoteWidgets+'discovery_view.dart', all, 'list',
    screen('发现与配对', ['可用设备｜客厅电视 · Android TV','附近设备｜书房电脑'], ['连接'],{fields:['主机地址｜192.0.2.10']}),
    screen('连接遥控设备', ['已发现｜客厅电视 · Android TV','附近设备｜书房电脑 · 需要配对'], ['连接设备'],{fields:['手动连接｜输入主机地址']}),
    '先列出自动发现的设备与信任状态，再提供手动地址。账号发现和局域网配对使用同一目标设备列表。');
  add(remote, 'remote-control', '播放遥控器', ctrl, all, 'remote',
    screen('客厅电视', ['漫长的季节 · 第 03 集｜已连接','播放进度｜18:42 / 54:10','画质｜原画','音轨／字幕｜普通话 · 中文'], ['暂停','停止','选集'],{tabs:['控制','媒体','方向键']}),
    screen('正在遥控客厅电视', ['漫长的季节｜第 03 集','进度｜18:42 / 54:10','音轨与字幕｜普通话 · 中文'], ['暂停','上一集','下一集'],{tabs:['控制','媒体','方向键'],hero:'漫长的季节'}),
    '将播放进度和暂停排在上方，音轨、画质和画幅等操作随当前播放能力出现。主机可由电视或桌面担任。');
  add(remote, 'remote-catalog', '浏览目标设备的媒体', remoteWidgets+'remote_host_catalog_view.dart', all, 'grid',
    screen('客厅电视', ['电影｜目标设备的媒体库','电视剧｜目标设备的媒体库','漫长的季节｜继续观看'], ['在目标设备播放'],{tabs:['控制','媒体','方向键'],fields:['搜索｜搜索目标媒体']}),
    screen('客厅电视的媒体库', ['电影｜家庭影院','电视剧｜家庭影院','漫长的季节｜继续观看'], ['在客厅电视播放'],{tabs:['控制','媒体','方向键'],fields:['搜索｜搜索这台设备的媒体']}),
    '保留远端媒体的浏览、搜索和下钻路径，把目标设备写入搜索框与播放按钮。');
  add(remote, 'remote-dpad', '方向键遥控', ctrl, all, 'remote',
    screen('客厅电视', ['方向键｜上、下、左、右','中心键｜确定','快捷操作｜首页、媒体库、搜索、设置'], ['返回浏览','首页'],{tabs:['控制','媒体','方向键']}),
    screen('方向键遥控', ['中央方向盘｜上下左右与确定','返回｜返回目标设备上一层','直达页面｜首页、媒体库、搜索、设置'], ['返回','首页'],{tabs:['控制','媒体','方向键']}),
    '让确定键进入方向盘中心，返回与主页放在其下；目标设备的四个导航入口另排一组。');
  add(remote, 'remote-track', '远端音轨与字幕', ctrl, all, 'choice',
    screen('选择音轨', ['普通话｜AAC 立体声 · 已选','粤语｜AAC 立体声']),
    screen('客厅电视的音轨', ['普通话｜AAC 立体声 · 正在使用','粤语｜AAC 立体声'],null,{hint:'选择后应用到正在遥控的设备。'}),
    '音轨及字幕选择面板共用目标设备的轨道清单，名称、格式与当前选择可同时核对。');
  add(remote, 'remote-reconnect', '遥控连接中断', ctrl, all, 'overlay',
    screen('正在重新连接', ['目标设备｜客厅电视','状态｜等待重新连接'], ['取消','立即重试']),
    screen('正在重新连接客厅电视', ['连接状态｜等待设备响应','操作｜可手动重试或取消本次重连'], ['立即重试','取消重连']),
    '将设备名和恢复动作留在原遥控界面，连接恢复后回到相同的控制标签。');
  window.atlasPages.push(...entries);
})();
