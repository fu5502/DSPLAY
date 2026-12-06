// A 深蓝观影、B 浅色信息分组、C 暖黑操作优先。lead 与页面方案中的控件名称一致。
(() => {
  const plans = window.layoutPlans || (window.layoutPlans = {});

  function page(id, from, to, ...choices) {
    const variants = choices.map(choice => {
      const [name, layout, lead, description] = choice.split('｜');
      return {name, layout, lead, why: description + '。'};
    });
    plans[id] = {variants, flow: [from, id, to]};
  }

  page('auth-entry', 'startup', 'auth-password',
    '本机影院｜feature｜在这台设备观看｜以本机媒体库作为首屏主卡，旁边说明登录可接续观看记录',
    '观看方式｜split｜使用已有账号｜把本机观看与账号同步并排说明，先看两种方式各自会保留什么',
    '登录直达｜compact｜登录 TTPlay｜已有账号的用户可直接登录，本机入口紧随其后');
  plans['auth-entry'].flowByDevice = {desktop: ['startup', 'auth-entry', 'auth-device-qr'], tv: ['startup', 'auth-entry', 'auth-device-qr']};
  page('auth-device-qr', 'auth-entry', 'home',
    '大屏迎宾｜spotlight｜第一步｜让登录码占据屏幕中央，把手机打开扫一扫的动作置于码下',
    '两步扫码｜steps｜第二步｜将手机识码、确认设备依次列出，码旁单列剩余时间',
    '登录切换｜sidecar｜使用账号密码登录｜让二维码与密码入口同时可聚焦，方便手边没有手机时切换');
  page('auth-password', 'auth-entry', 'home',
    '接续观影｜feature｜账号｜以恢复观看记录说明登录用途，账号框接在说明下方',
    '凭据填写｜editor｜密码｜按账号、密码顺序排列字段，在当前字段下展示输入错误',
    '回到片库｜focus｜登录｜将登录放在最后一个输入框下，已有账号可连续完成提交');
  plans['auth-password'].flowByDevice = {desktop: ['auth-device-qr', 'auth-password', 'home'], tv: ['auth-device-qr', 'auth-password', 'home']};
  page('auth-register', 'auth-password', 'home',
    '新观众入场｜feature｜账号名称｜从观众名称起笔，在同一张卡内完成首次注册',
    '邀请登记｜steps｜邀请码｜按起名、设置密码、验证邀请的顺序交代注册条件',
    '注册即入场｜compact｜注册并登录｜保留三个必填项，在邀请码下直接提交并进入片库');
  page('auth-camera', 'home', 'auth-consent',
    '头像扫一扫｜spotlight｜取景框｜首页点右上头像选「扫一扫登录」，取景框先对准大屏上的码',
    '设置扫码｜steps｜相册识别｜从设置打开扫一扫，依次说明取景识别、相册识别及设备确认',
    '首页快扫｜focus｜从相册选择｜首页快捷入口直接打开取景器，底部保留相册识码');
  page('auth-consent', 'auth-camera', 'home',
    '头像授权｜feature｜设备｜由首页头像发起扫码后，把电视名称作为确认凭据置于主卡',
    '设置核对｜index｜本次使用的账号｜从设置扫码后，将账号、设备和服务器并列供逐项核对',
    '快捷确认｜sheet｜确认登录｜首页快捷扫码后在底部面板看清目标设备，点确认完成登录');
  const cameraFlows = [
    ['home', 'auth-camera', 'auth-consent'],
    ['settings-hub', 'auth-camera', 'auth-consent'],
    ['home', 'auth-camera', 'auth-consent']
  ];
  const cameraLabels = [
    ['首页 · 右上头像菜单', '扫一扫登录', '核对设备并确认'],
    ['设置 · 扫一扫登录', '扫描设备登录码', '核对账号与设备'],
    ['首页 · 扫码快捷入口', '对准登录码', '确认登录']
  ];
  for (const id of ['auth-camera', 'auth-consent']) {
    plans[id].flowByVariant = cameraFlows;
    plans[id].flowLabels = cameraLabels;
  }
  page('account-sync', 'settings-hub', 'auth-entry',
    '观影交接｜resume｜观看与收藏记录｜先展示观看与收藏的同步范围，再选择是否退出账号',
    '同步清单｜index｜媒体源｜将观影记录和媒体源分行，列清立即同步与退出的关系',
    '同步后退出｜sheet｜同步后退出｜把保留进度后退出作为主动作，立即退出留在下方');
  page('profile-switch', 'settings-hub', 'home',
    '选观看者｜gallery｜小林｜按头像浏览家庭成员，在名字下显示对应服务器',
    '家庭档案册｜catalog｜客厅｜按名称列出个人与客厅档案，便于对照各自的连接',
    '新建与切换｜compact｜添加个人档案｜常用档案和添加按钮进入首屏，切换时无需翻到列表末尾');
  page('profile-add', 'profile-switch', 'server-picker',
    '新观众卡｜feature｜档案名称｜将新档案呈现为待命名的观看者卡片',
    '建档两步｜steps｜继续添加连接｜在名称框旁预告下一步选择服务器，呈现完整建档顺序',
    '快速建档｜editor｜档案名称｜只保留名称与继续按钮，让键盘输入后直接添加连接');
  page('profile-detail', 'profile-switch', 'server-connections',
    '观众与片库｜feature｜家庭影院｜以当前档案及默认影院为主体，连接列表放在身份卡下',
    '档案管理｜split｜连接管理｜名称编辑与服务器管理分栏，独立显示各自的提交动作',
    '更名直达｜editor｜保存名称｜把更名和保存排列在一起，将删除放在操作区末尾');
  page('server-connections', 'profile-detail', 'server-picker',
    '默认影院｜feature｜家庭影院｜首先展示当前档案默认使用的家庭影院',
    '连接名册｜catalog｜动画库｜按服务名与协议列出连接，默认标记与名称对齐',
    '连接扩充｜compact｜添加服务器｜首屏保留添加入口，其他连接逐行进入编辑');
  page('server-picker', 'profile-detail', 'server-discovery',
    '片库接入｜gallery｜Jellyfin｜用服务卡选择 Jellyfin 或 Emby，附上可用的发现方式',
    '协议选择｜index｜Emby｜分列协议连接和档案内借用，标明每种方式接下来需要的资料',
    '复用连接｜focus｜使用已有连接｜在支持借用的档案入口突出已有连接，省去地址和账号录入');
  page('server-borrow', 'server-picker', 'profile-detail',
    '家庭片库｜feature｜家庭影院｜优先显示家庭影院及所属档案，帮助认出想共享的片库',
    '按来源挑选｜catalog｜动画库｜按来源档案整理已有连接，每行显示协议与名称',
    '选中即添加｜sheet｜添加选中连接｜连接清单贴近提交按钮，选择后直接加入目标档案');
  page('server-discovery', 'server-picker', 'server-signin',
    '附近影院｜gallery｜同一网络中的服务器｜将发现的家庭影院作为可选卡片直接进入验证',
    '地址与发现｜split｜服务器地址｜并列手动输入地址与局域网发现，说明两种连接路径',
    '地址直连｜editor｜检查服务器地址｜先提供地址框与检查按钮，方便已有服务地址的人直接继续');
  page('server-signin', 'server-discovery', 'profile-detail',
    '影院登录｜feature｜服务器｜先显示已选影院和协议，再填写该服务器的登录凭据',
    '账号验证｜editor｜用户名｜在服务器摘要下按顺序填写用户名和密码，独立显示验证结果',
    '快速接入｜sheet｜使用快速连接｜在支持的 Jellyfin 服务上优先露出快速连接入口');
  page('server-quickconnect', 'server-signin', 'profile-detail',
    '影院连接码｜spotlight｜本次连接码｜六位码居中分组，便于对照另一台设备输入',
    '跨屏授权｜steps｜下一步｜先读取连接码，再到已登录的 Jellyfin 设备上批准，最后等待回执',
    '等候授权｜focus｜取消等待｜把等待状态与取消放在同一焦点区，离开时可退回账号登录');
  page('server-edit', 'server-connections', 'server-connections',
    '影院地址簿｜feature｜可用地址｜将编辑中的服务器标在地址上方，保留备用地址上下文',
    '多地址录入｜editor｜可用地址｜按一行一个地址展示主备地址并在框边给出格式提示',
    '保存即返回｜compact｜保存地址｜把保存贴在多行地址框下，提交后回到连接清单');
  page('phone-servers', 'home', 'phone-server-libraries',
    '常用影院｜feature｜家庭影院｜把家庭影院和它提供的电影、剧集放在首张卡',
    '服务器名录｜catalog｜动画库｜将每台服务器的协议、名称与媒体库类型对齐',
    '管理直达｜compact｜管理连接｜管理和添加放在服务器清单上端，连接维护少一次滚动');
  page('phone-server-libraries', 'phone-servers', 'movie-detail',
    '影院荐片｜gallery｜流浪地球 2｜进入服务器先看推荐海报，点影片进入详情',
    '按库浏览｜index｜选择媒体库｜先选服务器下的具体媒体库，再展开浏览、合集和类型',
    '筛片直达｜sidecar｜筛选｜把筛选与当前库放在首屏，调整条件后直接查看影片');
  page('settings-hub', 'home', 'playback-settings',
    '观影设置｜dashboard｜播放与字幕｜把播放、字幕与当前观众放在首屏，按观看任务进入设置',
    '功能目录｜index｜媒体源与资料库｜按媒体、设备、外观与诊断划分目录，子项摘要说明每组内容',
    '账号快办｜compact｜小林｜从首行账号打开同步与登录工具，设备和播放设置随后可达');
  page('general-settings', 'settings-hub', 'settings-hub',
    '开场选择｜feature｜打开应用时进入｜用当前启动页作主卡，帮助选择打开应用后先看到什么',
    '语言与启动｜index｜界面语言｜将界面语言和启动目标分组并直接显示当前值',
    '改启动页｜sheet｜打开应用时进入｜当前入口置顶，点选新的启动目标后即可返回');
  page('appearance-settings', 'settings-hub', 'theme-picker',
    '展架预览｜gallery｜卡片布局｜用一排电影海报关联布局、间距与剧集封面的变化',
    '显示分组｜index｜卡片间距｜将主题色、卡片密度和隐藏剧透按影响范围排列',
    '切换外观｜compact｜主题｜把主题放在第一行，隐藏剧透等常用开关可直接操作');
  page('theme-picker', 'appearance-settings', 'appearance-settings',
    '影院样片｜gallery｜深色｜用同一幅媒体卡片对照不同背景，并标出正在使用的主题',
    '配色目录｜catalog｜跟随系统｜按自动、浅色、深色和纯黑列出模式以及切换规则',
    '夜间切换｜compact｜OLED 纯黑｜将深色和纯黑色样排在一起，方便睡前快速选择');
  page('theme-editor', 'theme-picker', 'theme-picker',
    '画面试色｜spotlight｜预览｜用媒体卡片、文字与播放按钮展示正在调整的颜色',
    '逐项调色｜editor｜微调｜将当前色位、颜色值和色相等参数并排核对',
    '色值直填｜sheet｜颜色值｜允许直接填入已知色值，并在同一操作区保存主题');
  page('app-icons', 'appearance-settings', 'appearance-settings',
    '桌面图标墙｜gallery｜霓虹｜放大呈现每款备用图标，让高对比与浅色的差异可见',
    '图标名录｜catalog｜纸张｜在图标名称旁标注风格和选中状态，便于逐款对照',
    '还原图标｜compact｜默认｜把默认图标置于首位，方便恢复设备原有的 TTPlay 图标');
  page('supporter-sheet', 'appearance-settings', 'appearance-settings',
    '主题展台｜gallery｜预设主题｜先展示预设外观和图标，再说明它们属于一次购买的权益',
    '权益对照｜index｜自定义主题｜逐项说明自定义配色、预设主题与备用图标各能改变什么',
    '恢复权益｜sheet｜恢复购买｜把恢复已有购买与新购按钮并列，便于换设备后找回权益');
  page('playback-settings', 'settings-hub', 'subtitle-style',
    '观影偏好｜feature｜续播与跳转｜从接续观看与追剧切入，随后呈现连播、画面和声音',
    '播放设置目录｜index｜画面与音质｜按画面、声音、字幕、连播和播放器整理设置项及摘要',
    '字幕直达｜compact｜字幕与音轨｜字幕和音轨置于首屏，常改的播放选项可连续进入');
  page('subtitle-style', 'playback-settings', 'playback-settings',
    '银幕试字幕｜spotlight｜字号｜将一行中文字幕放在预览中心，调整字号即可对照阅读效果',
    '字形与位置｜editor｜位置｜把字形和位置分组，分别列出颜色、描边和底色',
    '描边快调｜sheet｜描边｜保留当前字幕预览，让增强轮廓和调背景相邻可调');
  page('external-player', 'playback-settings', 'external-player-add',
    '播放去向｜feature｜系统默认播放器｜突出当前接管播放的应用，同时保留外部播放总状态',
    '播放器名录｜catalog｜自定义播放器｜区分系统播放器、已配置的自定义项与添加入口',
    '外播开关｜compact｜外部播放｜将外部播放总开关摆在首行，开启后直接选择目标');
  page('external-player-add', 'external-player', 'external-player',
    '播放器名片｜feature｜显示名称｜先命名播放应用，让下次选播放器时能够辨认',
    '调用配置｜steps｜打开方式｜先选择打开方式，再按对应协议、包名或命令填写调用地址',
    '地址直填｜editor｜调用地址｜已知调用方式时直接编辑地址，保存动作紧贴输入框');
  page('mpv-config', 'playback-settings', 'playback-settings',
    '影院预设｜feature｜当前预设｜先显示正在使用的影院预设，再展开其播放参数',
    '逐行编辑｜editor｜01｜将行号与配置项对齐，方便定位并修改指定参数',
    '预设另存｜sheet｜另存为预设｜将另存动作放在配置末尾，调整后的参数可立即留作新预设');
  page('keyboard-map', 'playback-settings', 'keyboard-record',
    '播放键位｜dashboard｜播放／暂停｜让播放暂停与前后跳转占据首屏，显示各自的现用按键',
    '动作键位表｜index｜向前跳转｜按动作列与快捷键列对齐，成对查找快进和回退',
    '恢复键位｜compact｜恢复默认｜让恢复入口与映射清单同屏，修改后易于找回默认按键');
  page('keyboard-record', 'keyboard-map', 'keyboard-map',
    '按键试录｜focus｜刚刚按下｜将最近按下的组合键放大显示，松开后可确认识别结果',
    '新旧键对照｜split｜当前快捷键｜并列当前绑定和新录制的按键，保存前能直接比较',
    '录完即存｜sheet｜保存快捷键｜让保存紧跟刚录制的按键，取消则保留原绑定');
  page('library-management', 'settings-hub', 'settings-hub',
    '影院片库墙｜gallery｜电影｜将片库作为带来源名称的卡片，并标出首页是否显示',
    '来源分组｜catalog｜动画｜按来源服务器列出片库，同名库可通过服务器和显示状态区分',
    '管理所选库｜compact｜管理所选媒体库｜将已选库的操作集中显示，按该服务器能力刷新或扫描');
  page('about-app', 'settings-hub', 'license-index',
    '影院铭牌｜spotlight｜应用版本｜以品牌和当前安装版本为主体，保留开源许可入口',
    '版本与许可｜index｜开源组件｜把应用版本、依赖组件与许可文本按信息层级排列',
    '许可直达｜compact｜查看开源许可｜将查看许可证作为独立操作，一次进入组件清单');
  page('license-index', 'about-app', 'license-detail',
    '依赖展列｜catalog｜flutter｜让组件原名成为可点的条目，进入对应项目的许可正文',
    '按名查阅｜index｜collection｜对齐组件英文名和声明入口，按原名逐项核对',
    '组件速查｜compact｜provider｜每行只保留组件名与查看入口，更多依赖可同时出现在屏幕');
  page('license-detail', 'license-index', 'license-index',
    '署名阅读｜focus｜版权与许可｜让组件名称与作者位于正文上方，阅读区保持窄行宽',
    '条款分段｜index｜使用条件｜按原文段落区分版权和使用条件，保留英文条款',
    '正文直读｜compact｜使用条件｜收起外围信息，让使用条件从首屏开始连续阅读');
  page('diagnostic-logs', 'settings-hub', 'logs-uploaded',
    '播放时间线｜timeline｜20:41:05 · 警告｜按发生时间呈现播放、加载和缓冲事件，高亮最新警告',
    '日志明细｜index｜20:41:02 · 信息｜将时间、级别和消息对齐，方便定位一次播放会话',
    '反馈工具｜sidecar｜上传｜把复制和上传放在记录旁，清空与提交反馈分开操作');
  page('logs-uploaded', 'diagnostic-logs', 'diagnostic-logs',
    '反馈回执｜spotlight｜反馈时附上日志编号｜以回执编号作为主体，说明反馈时要带上这个编号',
    '编号说明｜index｜反馈时附上日志编号｜并列服务端返回的编号、用途和复制操作',
    '复制回执｜sheet｜复制编号｜在编号下直接复制，完成后回到诊断日志');
  page('backup-import', 'settings-hub', 'settings-hub',
    '档案恢复｜feature｜目标｜将要恢复设置的档案放在第一张卡，避免选错目标',
    '导入两步｜steps｜下一步｜先核对目标档案，再说明接下来会打开系统文件选择器',
    '选择备份｜sheet｜继续选择文件｜让选择备份文件成为确认区主操作，并保留取消');
  page('settings-reset', 'settings-hub', 'settings-hub',
    '重置说明｜focus｜此次操作｜在确认前集中说明本次会恢复哪些应用偏好',
    '范围核对｜split｜此次操作｜在同屏展示重置范围以及确认和取消的后果',
    '最后确认｜sheet｜取消｜将安全返回放在容易触达的位置，确认重置单独标明');
  page('image-cache', 'settings-hub', 'settings-hub',
    '封面缓存｜feature｜清理内容｜用封面和背景解释本机图片缓存的清理范围',
    '缓存核对｜index｜清理内容｜先列明此前浏览过的图片类别，再显示清理动作',
    '立即清理｜sheet｜清理缓存｜把清理按钮贴近范围说明，用户可核对后一次执行');
  page('account-pref-targets', 'settings-hub', 'account-pref-detail',
    '常用影院｜feature｜家庭影院｜把常用服务器与登录账号一起显示，选中后修改其播放偏好',
    '账号归属｜catalog｜家庭共享｜按服务器与账号配对列出，便于分辨同名观看者',
    '切换设置对象｜compact｜家庭影院｜每个账号只占一行，点中后直接进入对应偏好');
  page('account-pref-detail', 'account-pref-targets', 'account-pref-targets',
    '影院语言｜feature｜默认音轨语言｜在当前服务器账号下优先设置默认音轨与字幕语言',
    '偏好分类｜index｜媒体库显示｜将播放语言、字幕显示及媒体库展示分组呈现',
    '字幕快调｜compact｜字幕显示｜把字幕显示方式和默认字幕语言并排，方便连续调整');
  page('services-index', 'settings-hub', 'trakt-account',
    '观影服务台｜dashboard｜Trakt｜把追踪观看记录的服务和申请入库的服务分区展示',
    '服务目录｜index｜Seerr｜依次列出每项服务的用途和连接状态，区分记录同步与点播申请',
    '追番连接｜compact｜MyAnimeList｜让追番用户从紧凑清单直接进入常用的番剧记录账号');
  page('trakt-account', 'services-index', 'tracker-filter',
    '观影记录｜timeline｜同步已看状态｜以播放中上报、看完后同步两种时点组织 Trakt 选项',
    '同步范围｜index｜参与同步的媒体库｜在账号下依次列出进度、已看状态及哪些媒体库会同步',
    '上报开关｜compact｜播放时上报进度｜播放上报开关放在首行，方便临时调整进度分享');
  page('mal-account', 'services-index', 'tracker-filter',
    '番剧连载｜feature｜播放时上报进度｜让播放时上报成为 MAL 主卡，说明追番进度何时送出',
    '番剧库范围｜catalog｜参与上报的媒体库｜在已连接的 MAL 账号下列出允许参与上报的库',
    '账号快查｜compact｜已连接账号｜首行核对 MyAnimeList 用户，再就近调整上报或解绑');
  page('anilist-account', 'services-index', 'tracker-filter',
    '追番档案｜feature｜已连接账号｜以当前 AniList 观看者为中心，列出这次播放上报的去向',
    '上报条件｜index｜播放时上报进度｜分别展示上报是否开启、哪些库生效以及对应账号',
    '范围直达｜compact｜参与上报的媒体库｜将番剧库选择提前，方便新增或排除一个媒体库');
  page('simkl-account', 'services-index', 'tracker-filter',
    '观影追踪｜timeline｜播放时上报进度｜从播放上报展开到来源媒体库，并保留当前 Simkl 账号',
    '授权状态｜dashboard｜已连接账号｜将账号状态、上报范围和旧版授权升级条件分别展示',
    '更新授权｜sheet｜更新旧版授权｜检测到旧授权时将更新置顶，完成后继续使用现有上报设置');
  page('mdblist-account', 'services-index', 'tracker-filter',
    '片库上报｜feature｜参与上报的媒体库｜围绕送往 MDBList 的媒体库呈现账号与上报状态',
    '账号与开关｜index｜已连接账号｜把 MDBList 账号、播放时上报和库范围分项展示',
    '上报快切｜compact｜播放时上报进度｜把自动上报开关放在首屏，断开服务另有独立入口');
  page('tracker-filter', 'trakt-account', 'trakt-account',
    '挑选片库｜gallery｜电影｜以服务器和片库为选择卡，便于区分不同来源的同名电影库',
    '范围与规则｜split｜排除选中媒体库｜把选中的媒体库与包含、排除两种作用方式放在两区对照',
    '只同步所选｜sheet｜仅同步选中媒体库｜在勾选清单后直接应用只同步所选的模式');
  page('tracker-device-code', 'trakt-account', 'trakt-account',
    '大屏报码｜spotlight｜第一步｜把第三方服务的授权码放大显示，方便对照手机输入',
    '设备授权步骤｜steps｜第二步｜按打开授权页、输入代码和等待成功的顺序展示操作',
    '授权码速取｜compact｜复制授权码｜把复制代码与打开网页并排，减少在两个应用间往返');
  page('tracker-browser', 'anilist-account', 'anilist-account',
    '手机接力｜spotlight｜手机｜用二维码把网页授权交给手机，当前设备继续等待返回',
    '两种授权端｜split｜本机｜并列手机扫码与本机浏览器，说明授权完成后回到本页',
    '打开即授权｜focus｜打开授权页｜将浏览器入口放在等待状态之前，本机用户直接进入服务网页');
  page('seerr-connect', 'services-index', 'seerr-method',
    '点播站接入｜feature｜Seerr 服务地址｜从连接家庭点播站开始，在说明下填写该实例的地址',
    '先验后登录｜steps｜验证服务器｜把验证服务和选择账号分成前后两步，先确认地址可达',
    '实例直连｜editor｜Seerr 服务地址｜把地址框与验证按钮放在一起，粘贴地址后直接继续');
  page('seerr-method', 'seerr-connect', 'seerr-password',
    '影院账号登录｜feature｜Jellyfin｜以实例支持的媒体账号为主卡，明确接下来使用哪套凭据',
    '身份来源｜split｜Seerr 本地账号｜并列媒体服务器身份与本地身份，解释两者的账号来源',
    '本地账号直入｜compact｜Seerr 本地账号｜已有 Seerr 账号的用户可以直接选择本地密码登录');
  page('seerr-password', 'seerr-method', 'seerr-account',
    '点播站身份｜feature｜登录目标｜先认出要登录的 Seerr 实例，再输入其要求的凭据',
    '邮箱与密码｜editor｜邮箱｜按当前方式显示邮箱或用户名，密码字段下紧跟校验反馈',
    '提交并连接｜compact｜登录｜填完密码即可验证目标实例，直接进入已连接账号');
  page('seerr-account', 'services-index', 'services-index',
    '家庭点播站｜feature｜实例｜将已连接的点播实例作为主卡，登录身份随实例显示',
    '连接资料｜index｜服务地址｜分别列出地址、实例和登录方式，以便核对家里的不同服务',
    '解绑点播站｜sheet｜断开 Seerr｜在断开操作上方保留实例名称，便于辨认要解除的连接');
  page('downloads-queue', 'downloads-shows', 'downloads-rules',
    '追剧下载｜timeline｜漫长的季节 · 第 03 集｜按剧、季和集展开任务，让相邻剧集的进度连续可读',
    '任务管理台｜dashboard｜同步规则｜将当前任务和保持同步的规则分区，状态与动作对应同一个项目',
    '失败重试｜compact｜重试失败任务｜有失败任务时将重试置顶，逐集显示哪些下载仍在进行');
  page('downloads-shows', 'home', 'downloads-options',
    '离线剧架｜gallery｜漫长的季节｜用剧集海报和可播集数组织下载内容',
    '按剧归档｜catalog｜按剧集分组｜把剧名、季数、集数排成目录，保留按季或单集查看',
    '找已下剧集｜compact｜筛选｜把范围筛选置于剧集列表首端，快速定位已下载的集数');
  page('downloads-films', 'downloads-shows', 'downloads-options',
    '离线放映厅｜gallery｜长安三万里｜以影片海报和本地可播状态突出已经备好的电影',
    '影片归档｜catalog｜按影片分组｜按影片、合集或媒体库查看，名称与来源对齐',
    '离线选片｜compact｜筛选｜先筛出要看的下载影片，紧凑片单保留完整片名');
  page('downloads-music', 'downloads-films', 'music-album',
    '离线唱片架｜gallery｜城市夜航｜以专辑封面浏览下载的音乐，打开后查看本地曲目',
    '音乐归档｜catalog｜更改分组｜允许按专辑、曲目或媒体库整理，时长与专辑对齐',
    '即播唱片｜focus｜播放专辑｜在当前专辑旁提供播放入口，一次开始本地播放');
  page('downloads-options', 'downloads-shows', 'downloads-shows',
    '重排离线架｜gallery｜分组方式｜以当前内容类型说明换一种分组后会怎样排列离线作品',
    '分组与顺序｜index｜排序方式｜分别列出分组、显示范围及排序方式，保留当前取值',
    '范围速选｜sheet｜显示范围｜把可见范围放在轻量选项面板中，选择后回到下载列表');
  page('downloads-rules', 'downloads-queue', 'download-rule-remove',
    '追剧同步｜timeline｜漫长的季节｜以追剧进度为线索查看规则，片名下显示保留数量与启用状态',
    '规则一览｜index｜电影清单｜将剧集、片单的同步规则逐行列出，同时核对来源服务器',
    '规则维护｜compact｜管理规则｜在规则旁提供管理入口，方便暂停或移除指定内容的同步');
  page('download-location', 'settings-hub', 'settings-hub',
    '离线存放处｜feature｜当前保存到｜先展示当前离线目录，再给出选择新位置的操作',
    '目录选择｜split｜使用默认目录｜将当前目录、自选目录和系统默认路径的用途分开呈现',
    '更改保存处｜sheet｜选择文件夹｜从当前路径下直接打开系统文件夹选择器');
  page('download-background', 'download-sync-method', 'downloads-queue',
    '下载前检查｜feature｜检测结果｜开下载前先说明 Android 检测到的后台限制及其影响',
    '后台限制说明｜steps｜处理方式｜把受限原因、系统设置与返回继续的步骤按顺序呈现',
    '继续本次下载｜sheet｜仍然下载｜在保留限制说明的同时提供继续下载和调整系统设置');
  page('download-range', 'series-detail', 'download-sync-method',
    '下载下一段｜resume｜接下来 5 集｜从接下来要看的集数出发，让固定数量范围优先出现',
    '按范围选择｜index｜所有剧集｜按整剧、未看、固定数量及自定义数量解释每个选择',
    '只取未看｜compact｜只下载未看｜优先展示未看的选择，让追剧用户直接进入同步方式');
  page('download-how-many', 'download-range', 'download-sync-method',
    '备几集看｜feature｜要下载的集数｜将数字与集数单位放大，清楚标明当前剧集的下载量',
    '数量录入｜editor｜要下载的集数｜把单位、允许的输入与数值放在同一表单中',
    '数量确认｜sheet｜使用此数量｜将确认贴近数字输入，填完直接返回下载流程');
  page('download-sync-method', 'download-range', 'downloads-queue',
    '追剧跟更｜timeline｜以后也保持同步｜围绕后续新集是否继续下载展示同步选项',
    '两种下载｜split｜只下载这一次｜并排解释一次性下载与持续同步对后续集数的影响',
    '本次离线｜focus｜只下载这一次｜主操作启动本次下载，保持同步作为第二选择');
  page('download-version', 'movie-detail', 'downloads-queue',
    '画质选片｜gallery｜4K 版本｜以清晰度卡片对照可下载文件，突出同一作品的不同版本',
    '文件版本表｜index｜高清版本｜逐行列出可用版本及现有文件信息，便于核对所选文件',
    '选版即下｜compact｜高清版本｜用紧凑单选清单完成版本选择，随即继续下载');
  page('download-rule-remove', 'downloads-rules', 'downloads-rules',
    '停止跟更｜feature｜同步规则｜将即将停止的作品和规则名称作为确认主体',
    '规则与文件｜split｜同时删除已下载的项目｜对支持该选项的规则，把后续同步与已有文件分开核对',
    '确认移除｜sheet｜移除规则｜底部执行移除，上方保留文件处理选项及取消');
  page('remote-device-menu', 'home', 'remote-control',
    '正在放映｜feature｜客厅电视｜以正在放映的设备为主卡，片名和集数提示该由谁控制',
    '房间设备表｜index｜书房电脑｜把各房间的屏幕、在线情况与播放状态对齐',
    '发现新设备｜compact｜发现与配对｜已知设备可点选，列表旁留出发现及配对新设备的入口');
  page('remote-handoff', 'movie-detail', 'remote-control',
    '接续到电视｜resume｜客厅电视｜让当前影片与将接手播放的客厅电视同时出现',
    '选目标屏幕｜catalog｜书房电脑｜将房间、设备名与是否空闲放在同一行，先选对屏幕',
    '投到常用屏｜sheet｜客厅电视｜在影片操作下方直接选目标设备并发送当前媒体');
  page('remote-discover', 'remote-device-menu', 'lan-wait',
    '附近的屏幕｜gallery｜已发现｜把发现的客厅屏幕显示为设备卡，并标明配对状态',
    '发现与地址｜split｜手动连接｜将自动发现设备与手动连接地址分开，疑难连接也有入口',
    '连接此设备｜compact｜连接设备｜选中设备后直接发起连接，未受信任时进入配对');
  page('remote-control', 'remote-device-menu', 'remote-track',
    '客厅在播｜resume｜漫长的季节｜围绕正在播放的剧集集中展示进度、上下集和暂停',
    '遥控面板｜dashboard｜音轨与字幕｜把播放、进度、音轨与字幕分区，同时保留媒体和方向键标签',
    '暂停直达｜focus｜暂停｜让暂停成为首个可触达的控制，上一集与下一集排在两侧');
  page('remote-catalog', 'remote-control', 'remote-control',
    '接着在电视看｜resume｜漫长的季节｜先呈现目标设备可继续播放的作品，选择后送到电视',
    '远端媒体库｜catalog｜电视剧｜将远端的电影、电视剧和搜索分区，每项标明当前家庭影院',
    '点播到电视｜compact｜在客厅电视播放｜先搜索作品并在当前条目上发起远端播放');
  page('remote-dpad', 'remote-control', 'remote-control',
    '客厅方向盘｜focus｜中央方向盘｜以确定键为中心排布四向操作，适合看着电视盲按',
    '两组遥控键｜split｜直达页面｜把逐步导航的方向键与首页、媒体库等直达键分开',
    '返回与首页｜compact｜返回｜将最常用的返回和首页置于方向盘下缘，便于拇指连续操作');
  page('remote-track', 'remote-control', 'remote-control',
    '影院原声｜feature｜普通话｜以当前输出的语言和声道为主项，清楚标记正在使用的轨道',
    '音轨对照｜index｜粤语｜将语言与格式逐行对齐，可比较两条同格式音轨',
    '一键换轨｜sheet｜粤语｜当前轨道保留勾选，点另一条语言即可切换目标屏幕的音轨');
  page('remote-reconnect', 'remote-control', 'remote-control',
    '接回屏幕｜resume｜连接状态｜保留目标设备和当前播放上下文，等待后回原控制页',
    '连接诊断｜index｜操作｜先说明正在等设备响应，再列出重试和取消的作用',
    '重试遥控｜sheet｜立即重试｜将手动重试露在原遥控面板上，取消重连仍可就近选择');
  page('remote-host-session', 'remote-control', 'home',
    '接收屏幕｜feature｜当前连接｜以对端设备名为主体，显示本机当前在接收谁的遥控',
    '会话状态｜dashboard｜服务状态｜将连接来源和后台服务状态并列，分别说明收起与停止的后果',
    '收起会话｜sheet｜在后台运行｜将继续在后台接收作为主动作，并保留明确的停止接收');
  plans['remote-host-session'].flowNote = '这是保留实现的接收端会话。这里串起发送端遥控、接收端会话和返回首页的场景，当前主导航没有直接打开此面板的入口。';
  page('lan-pair', 'storage-lan', 'storage-lan',
    '对屏验码｜spotlight｜两端校验码｜将两端都能看到的码放大，紧邻请求配对的设备名',
    '配对资料｜index｜设备类型｜列出设备名、类型和校验码，逐项核对来源',
    '核准配对｜sheet｜确认配对｜把确认与取消放在码的下方，看对数字后直接表态');
  page('lan-wait', 'remote-discover', 'remote-control',
    '对端应答｜spotlight｜配对码｜让等待中的配对码保持醒目，用户可抬头核对电视',
    '确认进度｜steps｜连接状态｜标出本机已发起、对端待确认的次序，说明下一步在电视上做',
    '等待与退出｜sheet｜取消等待｜把目标设备和取消等待并排，放弃后能回到设备发现');
  page('startup', 'update', 'home',
    '影院开场｜spotlight｜家庭媒体库｜以应用标志和已连通的家庭媒体库作为启动画面的中心',
    '连接进度表｜timeline｜客厅收藏｜按服务器逐行更新连接结果，指出仍在等待的来源',
    '片库状态条｜compact｜家庭媒体库｜用紧凑状态行保留服务连接反馈，加载完成即进入首页');
  page('startup-failure', 'startup', 'startup-repair',
    '回到片库｜resume｜重新启动加载｜说明启动停在哪一步，并让用户先重试进入媒体库',
    '故障详情｜index｜诊断信息｜按发生位置、错误详情与诊断操作排列，方便反馈问题',
    '修复入口｜sheet｜修复设置｜在重试之外单列修复设置，进入下一步前可先查看诊断');
  page('startup-repair', 'startup-failure', 'startup-outcome',
    '恢复本机｜feature｜修复对象｜将无法读取的本机偏好放在中心，说明本次修复针对什么',
    '影响核对｜split｜登录状态｜并列修复对象和可能需要重新登录的情况，便于确认影响',
    '修复确认｜sheet｜确认修复｜在简短影响说明后提供执行按钮，返回操作留在同一面板');
  page('startup-outcome', 'startup-repair', 'startup',
    '恢复入场｜resume｜账号状态｜首先说明哪些登录信息得以保留，再进入下一次启动',
    '修复清单｜index｜备份文件｜将账号状态与备份位置分别展示，方便核对修复结果',
    '完成恢复｜sheet｜完成｜将完成置于首选位置，需要查看备份时就近进入管理');
  page('deep-item', 'media-actions', 'movie-detail',
    '影片分享卡｜spotlight｜打开时使用｜以片名和二维码为中心，并显示分享时关联的观看档案',
    '分享条件｜split｜打开时使用｜把目标作品、所用档案与扫码区域分栏展示',
    '链接即取｜sheet｜复制影片链接｜支持剪贴板的设备可直接复制影片链接，电视继续保留扫码');
  page('deep-profile', 'profile-switch', 'profile-switch',
    '档案邀请卡｜spotlight｜完成｜让档案名与二维码同屏，扫码者能认出将切换到哪个档案',
    '交接方式｜split｜复制档案链接｜并列出示二维码与复制链接两种交接方式，依设备能力展示',
    '快捷发档案｜sheet｜复制档案链接｜在支持的设备上直接取用档案链接，完成后返回档案清单');
  page('update', 'home', 'home',
    '更新预告｜feature｜本次更新｜先介绍与播放相关的变化，再提供当前渠道可用的更新操作',
    '版本与进度｜timeline｜当前进度｜将版本说明与当前下载或安装进度分区，便于跟踪过程',
    '更新去留｜sheet｜查看更新｜将查看更新、稍后再说和跳过本版本放在同一决策区');
  page('tv-keyboard', 'search-idle', 'search',
    '大屏输入｜focus｜键盘｜以方向键焦点为中心，所选字符和当前输入同时可见',
    '键盘分区｜split｜空格｜将字符区与空格、清空、搜索分区，减少遥控器查找按键的距离',
    '搜完即走｜compact｜搜索｜让提交键贴近输入内容，补字或清空后立即搜索媒体库');
})();
