/* 每条路线依次为进入位置、当前任务、完成后的位置。保留实现的路线用于改版评审。 */
(() => {
  const plans = window.layoutPlans ??= {};
  const v = (name, layout, lead, why) => ({ name, why, layout, lead });

  function plan(id, from, to, a, b, c, extra = {}) {
    plans[id] = { variants: [a, b, c], flow: [from, id, to], ...extra };
  }

  plan('storage-mounts', 'settings-hub', 'storage-browser',
    v('从片源进场','feature','家庭 NAS','先展示可播放的家庭片源，从来源卡进入文件。'),
    v('按状态巡检','dashboard','夸克网盘','按可用、待扫描和待授权组织卡片，便于逐项排查。'),
    v('直接加存储','compact','添加存储','把新增挂载放到来源列表前方，方便给片库补充文件。'),
    {flowByVariant:[['home','storage-mounts','storage-browser'],['settings-hub','storage-mounts','storage-quark'],['settings-hub','storage-mounts','storage-kind']]});
  plan('storage-kind', 'storage-mounts', 'storage-smb',
    v('按设备选源','gallery','家庭 NAS / 电脑共享','用硬盘、家庭 NAS 和网盘卡片解释影片放在哪里。'),
    v('按协议查找','index','WebDAV 服务','让熟悉服务器的用户直接按协议名称进入配置。'),
    v('网盘扫码起步','focus','夸克网盘','把夸克入口放到首选位，选完类型后继续扫码。'),
    {flowByVariant:[['storage-mounts','storage-kind','storage-smb'],['storage-mounts','storage-kind','storage-webdav'],['storage-mounts','storage-kind','storage-quark']]});
  plan('storage-local', 'storage-kind', 'storage-mounts',
    v('从目录建库','steps','文件夹路径','先确认影片所在目录，再设置它在片库中的名字。'),
    v('核对扫描边界','editor','扫描范围','把扫描范围和变更检查放在同一区域逐项核对。'),
    v('验证目录直存','compact','验证并保存目录','填写有效目录后即可验证保存，保留高级范围入口。'));
  plan('storage-smb', 'storage-kind', 'storage-mounts',
    v('沿共享路径连接','steps','共享文件夹名','依次填写主机与共享名，完整路径随填写顺序呈现。'),
    v('连接参数对照','split','备用服务器与域','将主连接、登录和备用服务器分栏核对。'),
    v('验证共享直存','focus','连接并保存','主机和共享名集中在保存按钮上方，便于添加简单共享。'));
  plan('storage-webdav', 'storage-kind', 'storage-mounts',
    v('从地址到目录','steps','主地址','沿主地址、账号、扫描目录分步完成连接。'),
    v('核对主备连接','editor','备用连接','将备用地址和证书选项放入独立配置组。'),
    v('验证地址直存','compact','测试连接并保存','常用地址与保存动作相邻，填写后立即验证。'));
  plan('storage-quark', 'storage-kind', 'storage-quark-qr',
    v('从网盘接入','feature','网盘授权','把网盘账号作为接入起点，授权后继续选影片目录。'),
    v('核对账号容量','dashboard','已使用空间','把容量、目录和自动检查集中展示，便于查看已绑定的账号。'),
    v('重新扫码直达','focus','重新扫码','授权失效时首屏直接换码，免去翻找高级凭据。'));
  plan('storage-quark-qr', 'storage-quark', 'storage-quark',
    v('以码为主','spotlight','授权状态','二维码占据中央，下方紧跟授权状态。'),
    v('按步骤核对','steps','失效后','把扫码、手机确认以及过期后的处理顺序写清楚。'),
    v('原位处理授权','sheet','取消授权','在原挂载表单上完成扫码或取消，返回原输入位置。'));
  plan('storage-folder-picker', 'storage-smb', 'storage-smb',
    v('循目录选片','catalog','电影','先见影片分类文件夹，进入下一级再核对所选目录。'),
    v('层级对照选择','split','返回上一级','当前路径和下级目录同时可见，方便避免误选父目录。'),
    v('选中当前目录','sheet','选择「家庭影片」','确认按钮直接写出当前目录名，停在目标层即可选用。'));
  plan('storage-browser', 'storage-mounts', 'storage-preview',
    v('从文件预览','gallery','山野来信.mkv','把可预览的视频文件与进入子文件夹的入口区分开。'),
    v('按目录查找','index','经典影片','沿目录层级列出子文件夹，再对照扩展名和大小。'),
    v('刷新当前目录','compact','刷新目录','把刷新动作贴近当前路径，立即核对新添加的文件。'));
  plan('storage-preview', 'storage-browser', 'storage-browser',
    v('画面优先预览','spotlight','暂停','视频占据主体，暂停键留在主画面附近。'),
    v('时间位置核对','timeline','定位进度','突出播放位置和总时长，方便拖到指定片段检查。'),
    v('连看目录文件','resume','返回目录','控制区保留返回文件目录的短路径，方便继续检查下一份素材。'));
  plan('storage-remove', 'storage-mounts', 'storage-mounts',
    v('确认来源身份','focus','将移除','先对照将移除的家庭 NAS，再选择是否继续。'),
    v('核对保留内容','split','继续保留','分别列出移除的配置和仍在设备上的原文件。'),
    v('行内移除挂载','sheet','保留挂载','以原来源卡为背景，把保留与移除列成两个明确动作。'));
  plan('storage-full-scan', 'storage-mounts', 'storage-mounts',
    v('确认扫描片源','focus','扫描范围','用单个来源作为视觉中心，先看这次到底扫描哪里。'),
    v('核对扫描影响','steps','完成后','从扫描范围读到索引更新结果，再决定是否开始。'),
    v('直接开始重扫','sheet','开始全盘扫描','从来源操作面板确认重扫，按钮旁保留影响说明。'));
  plan('storage-stop-scan', 'storage-mounts', 'storage-mounts',
    v('锁定当前任务','focus','当前任务','先呈现本次正在扫描的来源，方便确认要停止的任务。'),
    v('核对已保存项','split','停止后','把任务身份与停止后的保存结果分列。'),
    v('就地停止更新','sheet','停止更新','从当前任务面板选择继续或停止，随即返回挂载列表。'));
  plan('storage-metadata-service', 'settings-hub', 'settings-hub',
    v('围绕影片资料','feature','元数据服务','先说明影片资料来自哪个服务，再展示可用来源。'),
    v('资料偏好分组','editor','资料语言','把客户端语言与服务端提供的资料源分开核对。'),
    v('直接测试服务','compact','测试服务连接','从首行触发连通测试，回执显示在同一操作区。'));
  plan('storage-manual-match', 'library-pending', 'library-browse',
    v('按作品辨认','gallery','山野来信','通过候选作品卡核对年份、来源和同名条目。'),
    v('片名年份对照','split','片名 / 年份','把原文件、搜索条件和候选资料同时摆在眼前。'),
    v('快速选用结果','focus','选用此条目','明确当前候选后就地应用匹配，回到片库确认结果。'));
  plan('storage-results', 'storage-mounts', 'storage-manual-match',
    v('作品入库巡览','gallery','山野来信','以识别出的作品和版本启动浏览。'),
    v('按分类核查','index','夜航','从分类切换到条目清单，对照片名和版本。'),
    v('单片结果直查','compact','山野来信','点选作品即可核对版本并进入手动匹配，保留返回当前分类的位置。'));
  plan('storage-lan', 'settings-hub', 'lan-pair',
    v('客厅设备入口','feature','客厅电视请求配对','待配对的电视占首位，同时露出两端需核对的配对码。'),
    v('设备关系总览','dashboard','书房电脑','按待确认、已配对和新发现组织设备，处理多个终端。'),
    v('直接处理请求','sheet','接受配对','配对码与接受、拒绝操作放在当前请求卡内。'));

  plan('iptv-channels', 'home', 'iptv-options',
    v('按节目选台','feature','CCTV-1 综合','先展示正在播什么，将频道名和当前节目放在同一入口。'),
    v('按分组查台','catalog','CCTV-9 纪录','从央视频道或地方卫视分组中浏览频道和下一档节目。'),
    v('常看频道直达','compact','江南卫视','从收藏分组直接选台，保留频道操作和切线入口。'),
    {flowByVariant:[['home','iptv-channels','player'],['iptv-subscriptions','iptv-channels','iptv-channel-search'],['home','iptv-channels','iptv-options']]});
  plan('iptv-channel-search','iptv-channels','iptv-options',
    v('节目线索找台','gallery','CCTV-9 纪录','用结果卡同时展示分组与节目，帮助认出目标频道。'),
    v('分组范围检索','index','搜索家庭直播源','显示正在检索的订阅和输入条件，方便排除同名频道。'),
    v('命中频道即选','compact','城市纪录','紧凑列表保留频道名称，选中后立即进入播放操作。'));
  plan('iptv-options','iptv-channels','iptv-line',
    v('立即进入直播','spotlight','播放频道','把沿用当前线路播放作为首要动作。'),
    v('按线路做选择','split','选择线路','频道名和线路数量并列，便于判断是否手动切线。'),
    v('直达频道收藏','sheet','加入收藏','在频道卡旁完成收藏，并能返回原分组。'));
  plan('iptv-line','iptv-options','player',
    v('沿用主线路','focus','主线路','先突出默认可用的线路，确认目标频道后播放。'),
    v('线路主机对照','index','备用线路','按线路名和主机逐项比较同频道地址。'),
    v('原位切换线路','sheet','备用线路','将备选线路紧贴当前播放操作，便于观看时改选。'));
  plan('iptv-subscriptions','settings-hub','iptv-edit',
    v('从订阅看频道','feature','家庭直播源','让订阅自带频道规模和节目单摘要，便于选源进入。'),
    v('订阅资料总览','dashboard','地方台','逐个对照频道数、格式和节目单状态。'),
    v('直接添加订阅','compact','添加订阅','先提供录入新订阅的动作，再列出已有来源。'));
  plan('iptv-edit','iptv-subscriptions','iptv-subscriptions',
    v('从订阅建频道','steps','订阅地址','先录入直播订阅，再命名和选择节目单。'),
    v('节目单与请求','editor','节目单（EPG）','将订阅、EPG 和高级请求参数分组填写。'),
    v('粘贴链接即验','compact','校验并添加','快速录入订阅地址，直接使用校验并添加动作。'));
  plan('iptv-remove','iptv-subscriptions','iptv-subscriptions',
    v('核准目标订阅','focus','将移除','显示来源名与将消失的频道入口，再作决定。'),
    v('同步范围对照','split','影响范围','把本设备或账号下所有设备的影响写在动作旁。'),
    v('原订阅内确认','sheet','删除订阅','从当前订阅的操作面板完成删除或保留。'));
  plan('live-guide','home','live-program-detail',
    v('此刻正在播出','timeline','综合频道','用当前时刻定位节目，沿时间轴查找后续播出。'),
    v('频道时段对照','split','纪录频道','固定频道列后按行核对多个频道的同一时段。'),
    v('常看频道直达','compact','音乐频道','先选常看的频道，减少在节目网格中横向移动。'));
  plan('live-now','live-guide','live-airings',
    v('当下节目精选','feature','晚间新闻','先看正在播出的代表节目，再进入频道。'),
    v('即播节目清单','catalog','今夜有声','用栏目区分正在播出与稍后播出的节目。'),
    v('直查节目档期','compact','查看播出安排','在感兴趣的系列卡片上直接进入后续播出安排。'));
  plan('live-airings','live-now','live-program-detail',
    v('沿时间找场次','timeline','20:30　河流的故乡','沿日期时间线查看本系列接下来的各场播出。'),
    v('重播场次对照','index','09:00　河流的故乡','把同一集在不同日期的场次列齐，方便选择。'),
    v('直接打开本场','focus','查看本场节目','选中目标档期即可查看节目，保留所属频道。'));
  plan('live-guide-search','live-guide','live-program-detail',
    v('按节目找直播','spotlight','山河纪行','先展示命中的节目及其播出时间。'),
    v('频道节目分栏','split','江河纪行频道','频道结果显示频道号，节目结果单列并标日期。'),
    v('片名直达档期','compact','查看节目详情','输入后优先定位要看的节目场次，直接打开详情。'));
  plan('live-program-detail','live-guide','player',
    v('从本期看起','feature','本期内容','用本期概要与播出时段帮助决定是否进入直播。'),
    v('播出录制并列','split','设置录制','将播放与录制操作并列在节目和频道信息旁。'),
    v('一键观看直播','focus','观看直播','节目时间与播放动作置于同一焦点区。'),
    {flowByVariant:[['live-guide','live-program-detail','player'],['live-airings','live-program-detail','live-record-options'],['live-guide-search','live-program-detail','player']]});
  plan('live-reorder','live-guide','live-guide',
    v('依收看顺序排','timeline','01　综合频道','按收看习惯纵向排列频道，突出当前移动的位置。'),
    v('按序号逐项排','index','02　纪录频道','序号、名称和移动手柄对齐，便于核对最终顺序。'),
    v('当前频道操作','sheet','移除所选频道','先选定频道，再在当前面板完成移动或移除。'));
  plan('live-recordings','live-guide','live-record-options',
    v('沿播出时间看','timeline','山河纪行','把将要录制的节目依开始时间排列。'),
    v('计划规则对照','dashboard','今夜有声','区分即将录制的单场计划和控制后续剧集的长期规则。'),
    v('直接刷新计划','compact','刷新录制计划','在计划列表前放置刷新，方便核对刚录入的节目。'));
  plan('live-record-options','live-program-detail','live-recordings',
    v('跟随节目录制','steps','录制节目','从所选节目开始，依次确定单集或系列及保存位置。'),
    v('录制参数分组','editor','更多录制选项','将存储目标与 DVR 提供的个别录制偏好分组。'),
    v('即刻确认录制','focus','确认录制','将当前录制范围和确认动作靠近，便于沿用已有设置。'));
  plan('live-cancel-record','live-recordings','live-recordings',
    v('按本场次核准','focus','这次播出','用本次播出的时间与频道锁定取消对象。'),
    v('取消影响核对','split','影响','区分本场录制与系列规则，保留计划范围说明。'),
    v('原计划内取消','sheet','取消本次','在选中计划上确认取消，不需要重新寻找录制项。'));
  plan('live-delete-rule','live-recordings','live-recordings',
    v('聚焦系列规则','focus','规则范围','用节目名和系列范围明确正在处理的规则。'),
    v('核对后续影响','split','删除后','列出删除后的后续集数安排，便于判断影响。'),
    v('就地清除规则','sheet','删除系列规则','在原系列规则上确认删除，保留退出动作。'));
  plan('live-join','live-program-detail','player',
    v('从开头追节目','resume','从节目开头','将节目开头与已经播出的时长放在首位。'),
    v('两种起点对照','split','从节目开头','并列显示回看起点与当前直播时刻。'),
    v('直接加入实况','focus','直接看直播','优先进入当前直播画面，仍可选择回看。'));

  plan('server-scraper','library-pending','library-pending',
    v('从在途任务看','timeline','扫描中','沿扫描、待补资料到未匹配查看服务器片库的处理进度。'),
    v('资料策略总览','dashboard','元数据来源','以资料源、识别设置与扫描策略组织服务器配置。'),
    v('直达未匹配项','compact','重试未匹配','先定位未匹配项的重试动作，再按需更改设置。'));
  plan('server-match','media-actions','movie-detail',
    v('从候选海报认','gallery','山野来信','用候选作品、年份和资料来源辨别同名影片。'),
    v('按资料编号查','editor','搜片名或资料 ID','搜索词、来源和目标分类在同一区域调整。'),
    v('确认条目即用','focus','使用此匹配','为当前候选保留明确的应用动作，确认后回到影片。'));
  plan('server-edit-metadata','media-actions','movie-detail',
    v('从影片名片改','feature','影片名 / 原名','围绕当前作品显示中文片名、原名和年份，便于核对身份。'),
    v('分组编辑资料','editor','年份与分类','按识别信息、展示资料及保护修改逐组编辑。'),
    v('锁定修改直存','compact','保存到服务器','把防止自动覆盖选项靠近保存动作。'));
  plan('server-unmatch','media-actions','library-pending',
    v('核对这部作品','focus','变更','用作品名确认要解除的资料关联。'),
    v('查看退回去向','steps','下一步','先解释移除匹配，再指出在未匹配队列中重新识别的路径。'),
    v('直接退回待配','sheet','退回未匹配','从作品操作面板确认后回到待匹配的任务。'));
  plan('server-tv-restricted','library-pending','library-browse',
    v('返回客厅片库','focus','返回片库','在电视上确认管理受限后，遥控器可直接返回片库。'),
    v('核对可用终端','split','当前设备','把当前电视和所需管理终端放在同一视图中。'),
    v('保留任务提示','sheet','要编辑的设置','短面板保留用户原本要编辑的项目名，方便换设备继续。'));

  plan('family-sources','family-edit-webdav','family-edit-smb',
    v('从家庭片源进','feature','家庭 NAS','先展示家庭来源与可用目录，让成员按来源理解片库。'),
    v('家庭来源巡检','dashboard','客厅 Jellyfin','把扫描型来源与直连型服务器的可达和同步状态并列。'),
    v('直接同步片库','compact','同步家庭片库','把同步动作放在来源列表顶部，方便核对家庭片库变化。'),
    {flowByDevice:{tv:['home','family-sources','library-browse']}});
  plan('family-kind','family-sources','family-edit-quark',
    v('按存储位置选','gallery','夸克网盘','按网盘、家庭文件和服务器辨认影片位于哪里。'),
    v('按服务类型选','index','Emby / Jellyfin','分组列出文件协议、媒体服务器与直播订阅。'),
    v('直达家庭直播','focus','IPTV','突出家庭直播订阅的添加入口。'),
    {flowByVariant:[['family-sources','family-kind','family-edit-quark'],['family-sources','family-kind','family-edit-jellyfin'],['family-sources','family-kind','family-edit-iptv']]});
  plan('family-edit-quark','family-kind','family-sources',
    v('从网盘授权建库','steps','网盘授权','扫码后再为家庭选择影片目录，最后命名。'),
    v('核对共享范围','editor','扫描哪些文件夹','将共享目录和检查变更的条件放在同组核对。'),
    v('验证授权即同步','focus','验证并同步到家庭','明确授权给家庭后，直接验证并同步已有配置。'));
  plan('family-edit-webdav','family-kind','family-sources',
    v('从地址选家庭库','steps','连接地址','先连接家庭 WebDAV 服务，再选对家庭可见的目录。'),
    v('主备与账号对照','editor','高级连接','检查账号、备用地址与证书配置后再提交。'),
    v('验证目录后共享','focus','验证并同步到家庭','定位验证与家庭同步动作，便于沿用当前目录。'));
  plan('family-edit-smb','family-kind','family-sources',
    v('从局域网找片','steps','共享位置','先核对服务器和共享名，之后再选同步目录。'),
    v('身份目录对照','split','登录身份','将登录身份与可共享的目录放在同一视野内。'),
    v('直存家庭共享','compact','验证并同步到家庭','把验证和家庭同步合并成表单末端的主要操作。'));
  plan('family-edit-emby','family-kind','family-sources',
    v('从影库地址接入','steps','Emby 地址','先指定家人要直连的 Emby，再录入登录资料。'),
    v('核对家庭身份','editor','家庭账号','分组对照地址、家庭账号和保留会话的密码字段。'),
    v('验证账号即共享','focus','验证并同步到家庭','直接验证这组 Emby 登录资料并同步至家庭。'));
  plan('family-edit-jellyfin','family-kind','family-sources',
    v('从家庭影库进入','feature','Jellyfin 地址','将 Jellyfin 地址作为家庭成员的直连目标突出展示。'),
    v('服务器凭据核查','editor','登录密码','按服务器、家庭账号和密码分组核对连接配置。'),
    v('直接同步连接','compact','验证并同步到家庭','用单一主动作验证并同步已填好的 Jellyfin 连接。'));
  plan('family-edit-iptv','family-kind','family-sources',
    v('从频道订阅进入','steps','家庭订阅地址','先填写频道清单，再选择与这份清单关联的节目单。'),
    v('节目单请求分组','editor','节目单来源','节目单地址和请求头分组填写，便于定位订阅问题。'),
    v('直接共享直播','compact','验证并同步到家庭','粘贴家庭直播订阅后直接校验并同步。'));
  plan('family-stop-scan','family-sources','family-sources',
    v('聚焦正在扫描','focus','继续扫描','显示当前家庭来源，保留继续扫描的选择。'),
    v('核查扫描进度','split','已上报部分','分别说明已经上报和还未扫完的文件会如何处理。'),
    v('就地停本次扫描','sheet','停止本次扫描','在该来源卡上停止本次任务，方便返回查看进度。'));
  plan('family-remove-folder','family-sources','family-sources',
    v('定位目标文件夹','focus','目录','独立展示要移除的扫描目录及其路径。'),
    v('核对目录归属','split','所属来源','同时核对家庭来源名和目录，区分同名子文件夹。'),
    v('当前目录内移除','sheet','移除目录','从选中目录打开小面板，完成后回到原来源。'));
  plan('family-remove','family-sources','family-sources',
    v('锁定家庭来源','focus','对象','以来源名称为中心，先确认是哪一份家庭共享数据。'),
    v('共享影响核对','split','同步影响','并列展示被移除的索引和凭据，以及相关家庭来源。'),
    v('就地移除来源','sheet','删除家庭来源','从具体来源的操作面板确认，便于放弃并保留。'));

  plan('server-mounts','server-scraper','server-mount-local',
    v('按服务器影库选','feature','服务器影库','用影库名称、视频量与匹配数识别服务器上的内容。'),
    v('逐源核查进度','dashboard','家庭 NAS','各挂载的类型、扫描状态和已匹配数量可并排比较。'),
    v('直接启动扫描','compact','扫描全部','优先放置全量扫描入口，保留逐源处理操作。'));
  plan('server-mount-local','server-mounts','server-host-dir',
    v('沿主机路径找库','steps','服务器上的路径','从服务器根目录逐层确认影片在宿主机的位置。'),
    v('配置状态核对','editor','状态','把挂载名称、宿主路径和启用状态分组检查。'),
    v('直接验证目录','compact','测试服务器连接','优先验证服务器能否读取当前目录，随后保存。'));
  plan('server-mount-smb','server-mounts','server-mounts',
    v('从共享目录接入','steps','共享目录','先确认服务器要访问的共享位置，再输入身份信息。'),
    v('凭据对照编辑','editor','新密码','将现有身份与可选新密码同组，说明可保留原凭据。'),
    v('测试共享即存','compact','测试服务器连接','从当前 SMB 表单直接测试，成功后保存挂载。'));
  plan('server-mount-webdav','server-mounts','server-mounts',
    v('沿网络目录接入','steps','服务器读取的根目录','从 WebDAV 服务进入其根目录，再确认访问身份。'),
    v('地址凭据对照','split','凭据','网络端点、根路径与凭据可同时核对。'),
    v('直测远程挂载','focus','测试服务器连接','突出由服务器发起的连接测试，便于配置完马上验证。'));
  plan('server-mount-quark','server-mounts','server-quark-qr',
    v('从网盘扫码接入','steps','网盘授权','先为服务器授权网盘，再处理挂载配置。'),
    v('授权会话核查','editor','会话信息','区分凭据保存位置、授权状态与启用状态。'),
    v('直接保存授权','focus','保存挂载','为已授权的挂载提供短提交路径，同时保留重新授权。'));
  plan('server-host-dir','server-mount-local','server-mount-local',
    v('循影片目录进入','catalog','films','以影片目录为前景，从宿主机的文件夹层级选择路径。'),
    v('主机路径核对','index','上一级','固定当前完整路径与上一级操作以便检索。'),
    v('采用当前位置','sheet','使用 /media','将当前目录名写进确认动作，免去重新输入路径。'));
  plan('server-quark-qr','server-mount-quark','server-mount-quark',
    v('扫码绑定服务器','spotlight','凭据用途','二维码居中，旁边标明授权给服务器存储。'),
    v('核对授权对象','steps','凭据用途','先确认服务器挂载的用途，再扫二维码并在手机确认。'),
    v('原挂载内授权','sheet','取消授权','在当前网盘配置上方完成扫码或取消，保留原挂载信息。'));
  plan('server-external','server-external-edit','server-external-edit',
    v('从外部影库进入','gallery','家庭 Emby','以家庭媒体库作为入口，清楚标明由服务器代理访问。'),
    v('按认证方式巡检','dashboard','书房 Jellyfin','将启用状态与账号或 API Key 认证方式并排核对。'),
    v('直接添加代理','compact','添加外部服务器','把新建外部媒体服务器移到已有连接之前。'));
  plan('server-external-edit','server-external','server-external',
    v('从代理地址接入','steps','访问地址','先确认外部媒体库的访问地址，再选择认证手段。'),
    v('认证字段对照','editor','认证方式','按账号密码或 API Key 展开相应字段，保留证书设置。'),
    v('服务器直测连接','focus','由服务器测试','将测试按钮放在凭据旁，明确校验从代理服务器发起。'));
})();
