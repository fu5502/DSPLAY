/* DSplay 媒体页面布局评审。每组三项依次用于 A、B、C 版。 */
(() => {
  const plans = window.layoutPlans || (window.layoutPlans = {});
  function choices(items) {
    return items.map(([name, layout, lead, why]) => ({ name, why, layout, lead }));
  }
  function page(id, previous, next, variants, options = {}) {
    const flow = [previous, id, next];
    const plan = { variants: choices(variants), flow, ...options };
    if (options.flowByVariant) {
      plan.flowByVariant = ['A', 'B', 'C'].map(version => options.flowByVariant[version] || flow);
    }
    plans[id] = plan;
  }

  page('home', 'startup', 'movie-detail', [
    ['续播大海报', 'feature', '接着看', '用上次观看的影片铺满主推荐区，片名下方显示观看进度。'],
    ['片库栏目页', 'dashboard', '最近入库', '用浅色栏目把续播记录列成清单，最近入库以海报排列，片名和进度都能直接扫读。'],
    ['开屏接着看', 'resume', '继续播放', '把续播键放在首页第一个操作位，从上次的进度直接进入影片。'],
  ], { flowByVariant: { C: ['startup', 'home', 'player'] } });
  page('home-empty', 'startup', 'storage-mounts', [
    ['影院待开场', 'spotlight', '添加文件源', '第一张海报位留给入库入口，说明影片加入后会出现在哪里。'],
    ['首次入库指引', 'steps', '添加文件源', '依次展示连接来源、等待扫描和返回首页三个环节。'],
    ['直接添加来源', 'focus', '添加文件源', '把添加入口放在首屏中央，缩短首次建库的操作距离。'],
  ], {
    flowByDevice: { tv: ['startup', 'home-empty', 'home'] },
    variantsByDevice: {
      tv: choices([
        ['客厅影院等片', 'spotlight', '刷新', '在空海报位说明媒体库尚无影片，保留刷新状态的入口。'],
        ['入库后再刷新', 'steps', '刷新', '按先添加内容、再回到电视刷新两步说明首次使用。'],
        ['立即刷新片库', 'focus', '刷新', '默认聚焦刷新，家人加好影片后按确认键即可重新获取。'],
      ]),
    },
  });
  page('phone-category', 'home', 'movie-detail', [
    ['分类海报墙', 'gallery', '山野来信', '分类下使用大幅封面，点选海报即可打开电影。'],
    ['分类索引页', 'index', '电影', '把全部、电影和剧集并列，当前分类始终留在片名前。'],
    ['按条件找片', 'compact', '筛选与排序', '筛选与排序靠近当前分类，方便连续缩小影片范围。'],
  ]);
  page('hub-detail', 'home', 'movie-detail', [
    ['新片展映墙', 'gallery', '山野来信', '用栏目首部作品带出整面海报，延续首页选片体验。'],
    ['入库排序表', 'index', '入库时间', '排序依据紧邻片名，便于对照年份、片名和入库时间。'],
    ['评分选片栏', 'catalog', '评分', '把评分排序放在列表入口，快速找到栏目中的高分片。'],
  ]);
  page('search', 'search-idle', 'movie-detail', [
    ['首条命中预览', 'spotlight', '山野来信', '最接近搜索词的电影占据预览位，并在片名下显示来源。'],
    ['分类检索结果', 'index', '全部', '把电影、剧集和人物拆成筛选标签，保留同名作品的年份。'],
    ['演员作品入口', 'compact', '林野', '突出已命中的演员条目，方便从人名跳转到作品。'],
  ], { flowByVariant: { C: ['search-idle', 'search', 'actor-detail'] } });
  page('search-idle', 'home', 'search', [
    ['片库搜片入口', 'spotlight', '输入后在已连接的媒体库中查找', '大号搜索框占据主视觉，提示输入片名、剧名或演员。'],
    ['检索范围说明', 'split', '输入后在已连接的媒体库中查找', '把支持的搜索对象与检索范围分区，明确结果来自已连接的库。'],
    ['直接输入片名', 'focus', '输入后在已连接的媒体库中查找', '搜索框首先获得焦点，进入后即可输入关键词。'],
  ]);
  page('search-empty', 'search-idle', 'search', [
    ['保留原词重搜', 'spotlight', '修改关键词', '醒目展示刚刚输入的片名，让用户从原词继续修改。'],
    ['换词查找提示', 'steps', '试试去掉年份，或输入主演姓名', '把去掉年份和改搜主演的建议放在原始查询下。'],
    ['立即修改查询', 'focus', '修改关键词', '原词和修改按钮紧邻，方便少改几个字重新搜索。'],
  ]);
  page('explore', 'home', 'catalog-detail', [
    ['本期作品推荐', 'feature', '查看作品', '以一部外部目录作品开场，点主按钮进入其资料页。'],
    ['分类热榜导览', 'dashboard', '热门电影', '将热门电影、正在热播分区展示，每一栏保留媒体类型。'],
    ['切换目录来源', 'sidecar', '切换来源', '将来源选择贴近目录入口，切换后直接浏览新片目。'],
  ]);
  page('catalog-search', 'explore', 'catalog-detail', [
    ['目录首选作品', 'spotlight', '落日渡口', '先预览第一部候选作品，显示年份和类型以便辨认。'],
    ['同名作品对照', 'index', '渡口往事', '对齐两部候选的片名、年份和类别，方便逐行比较。'],
    ['连续更换关键词', 'focus', '切换关键词', '搜索词紧邻结果区，无需退出目录即可换词。'],
  ]);
  page('catalog-detail', 'explore', 'movie-detail', [
    ['海报作品详情', 'feature', '演员与主创', '首屏以作品画面和演职员入口为主，保留目录来源。'],
    ['入库状态对照', 'split', '可观看', '可观看状态与来源评分同屏，便于判断家中媒体库是否已收录。'],
    ['直接打开片库', 'focus', '进入媒体库', '把本地已匹配的作品入口放在片名旁，直接进入可播放详情。'],
  ]);
  page('catalog-request', 'catalog-detail', 'catalog-detail', [
    ['选季申请卡', 'feature', '申请范围', '先展示正在申请的剧集与季，再确认本次申请范围。'],
    ['分步填写申请', 'steps', '清晰度', '按季、清晰度和目标服务器排列申请条件，便于提交前复核。'],
    ['确认当前申请', 'sheet', '提交申请', '在底部固定提交按钮，旁边保留本次选择的范围。'],
  ]);

  page('library-browse', 'home', 'movie-detail', [
    ['电影封面展架', 'gallery', '山野来信', '用海报辨认作品，浏览标签和媒体库名称保持可见。'],
    ['片库栏目索引', 'index', '浏览', '把推荐、浏览、合集和播放列表统一放在库级导航。'],
    ['条件快速找片', 'sidecar', '筛选', '将筛选贴近影片网格，调整条件后直接回看结果。'],
  ], { flowByDevice: { phone: ['phone-server-libraries', 'library-browse', 'movie-detail'] } });
  page('library-recommended', 'library-browse', 'movie-detail', [
    ['本库精选片', 'feature', '雨夜回声', '用大图呈现当前库的精选片，突出片名与类型。'],
    ['新片续播分区', 'dashboard', '本库新片', '分别列出新入库和观看中的影片，保留栏目边界。'],
    ['直接续看旧片', 'resume', '继续观看', '观看中的片放在首组，每张卡带有剩余时间或集数。'],
  ]);
  page('library-collections', 'library-browse', 'collection-detail', [
    ['主题合集封面', 'gallery', '山海之间', '每个合集用独立封面展示，片名与数量贴在图下。'],
    ['合集目录清单', 'index', '华语银幕', '以目录行对齐合集总数和代表作，适合快速扫读。'],
    ['精选合集直达', 'spotlight', '镜头里的四季', '突出一个可直接打开的合集，其他合集收在其后。'],
  ]);
  page('library-genres', 'library-browse', 'library-browse', [
    ['类型主题海报', 'gallery', '剧情', '使用题材封面帮助辨认剧情、纪录和悬疑等入口。'],
    ['影片类型索引', 'index', '纪录', '每种类型各占一行，并标清将打开本库的筛选结果。'],
    ['题材快捷按钮', 'compact', '悬疑', '将题材压成紧凑按钮，一次选择即可进入对应片目。'],
  ]);
  page('library-playlists', 'library-browse', 'playlist-detail', [
    ['主题片单封面', 'gallery', '周末片单', '用代表影片展示片单气质，在封面下保留片目数量。'],
    ['片单目录清单', 'index', '夜间观影', '按行展示片单、影片数量和代表作，便于多单对照。'],
    ['常看片单入口', 'compact', '全家一起看', '把常用片单压在首屏，点片单名即可进入内容列表。'],
  ]);
  page('library-pending', 'library-browse', 'storage-manual-match', [
    ['待认影片预览', 'spotlight', 'Riverside.2024.mkv', '先放大当前文件名，帮助辨认尚未获得海报的影片。'],
    ['待识别文件表', 'index', 'Train.S01E03.mkv', '按文件列出电影或剧集及当前匹配状态。'],
    ['快速重新刮削', 'focus', '重新刮削', '选中文件后紧接重新刮削入口，减少往返操作。'],
  ]);
  page('library-folders', 'browse-group', 'movie-detail', [
    ['目录影片预览', 'split', '山野来信.mkv', '目录旁给视频文件留出预览位置，打开前先辨认文件。'],
    ['文件夹层级表', 'index', '家庭电影', '路径在上、目录在下，同级文件夹和视频分别列出。'],
    ['返回上级目录', 'compact', '上一级', '固定上一级入口，便于在相邻目录间反复找片。'],
  ]);
  page('library-picker', 'library-browse', 'library-browse', [
    ['当前影库聚焦', 'spotlight', '家庭电影', '在切换前先标出当前媒体库和所属服务器。'],
    ['按服务器分库', 'index', '家庭剧集', '同一服务器上的媒体库排在一起，方便核对名称。'],
    ['片库一键切换', 'sheet', '纪录片', '用紧凑的切库面板直接选目标，选中后返回浏览。'],
  ]);
  page('browse-options', 'library-browse', 'browse-filters', [
    ['当前浏览配置', 'spotlight', '显示内容', '优先展示当前浏览对象，让用户先决定看电影还是文件夹。'],
    ['浏览设置总览', 'dashboard', '排列方式', '显示内容、筛选条件和排列方式分区，并显示各自的当前值。'],
    ['筛选条件直达', 'sheet', '筛选条件', '把筛选条件放在最易到达的位置，直接打开条件列表。'],
  ], { flowByVariant: { A: ['library-browse', 'browse-options', 'browse-group'], B: ['library-browse', 'browse-options', 'browse-sort'] } });
  page('browse-group', 'browse-options', 'library-browse', [
    ['按剧封面浏览', 'spotlight', '按剧名', '突出一剧一封面的组织方式，并说明封面代表整部剧。'],
    ['分组方式比较', 'index', '按季', '把按剧、按季和按集的粒度逐行说明，便于选择。'],
    ['文件目录直达', 'sheet', '按文件夹', '将来源目录作为快捷分组，选中后直接按文件夹找片。'],
  ], { flowByVariant: { C: ['browse-options', 'browse-group', 'library-folders'] } });
  page('browse-sort', 'browse-options', 'library-browse', [
    ['新入库优先', 'spotlight', '入库时间', '将入库时间与最近在前的说明放在第一个排序位。'],
    ['排序字段索引', 'index', '片名', '片名、上映年份和评分按字段排列，升降序单独显示。'],
    ['排序方向快切', 'compact', '降序', '把升序和降序紧贴当前字段，无需重新选择排列依据。'],
  ]);
  page('browse-filters', 'browse-options', 'filter-values', [
    ['当前条件卡片', 'spotlight', '类型', '先看已选择的剧情类型，再决定是否追加筛选条件。'],
    ['影片条件分组', 'dashboard', '年份', '将类型、年份、片名和入库时间分别呈现，便于组合。'],
    ['筛完直接看片', 'sheet', '查看影片', '在条件面板底部保留查看影片入口，快速回到结果。'],
  ], { flowByVariant: { C: ['browse-options', 'browse-filters', 'library-browse'] } });
  page('filter-values', 'browse-filters', 'browse-filters', [
    ['已选题材聚焦', 'spotlight', '剧情', '把当前已选的剧情单独强调，避免再次选择相同条件。'],
    ['可选类型清单', 'index', '悬疑', '所有题材使用对齐的勾选位，方便一次选择多个类型。'],
    ['确认题材结果', 'sheet', '查看结果', '将结果按钮固定在选项旁，勾选完成后立即应用。'],
  ]);
  page('filter-text', 'browse-filters', 'browse-filters', [
    ['片名匹配示例', 'split', '匹配示例', '输入条件旁展示能命中的片名，便于理解包含关系。'],
    ['文本条件编辑', 'editor', '匹配方式', '分开填写关键词和匹配规则，两者始终可核对。'],
    ['关键词快筛', 'focus', '关键词', '聚焦关键词输入，保留一步应用入口。'],
  ]);
  page('filter-range', 'browse-filters', 'browse-filters', [
    ['起止区间预览', 'timeline', '最短片长', '将时间范围的起点和终点并排表示，直观看到片长区间。'],
    ['上下限双输入', 'editor', '最大片长', '把两端输入框和分钟单位对齐，只填一端也容易辨认。'],
    ['片长范围快选', 'sheet', '应用范围', '底部显示应用范围，填完片长即可回到条件面板。'],
  ]);
  page('filter-date', 'browse-filters', 'browse-filters', [
    ['入库时间轴', 'timeline', '最近一周', '按离现在的远近排列时间段，优先看到本周新片。'],
    ['日期范围索引', 'index', '全部时间', '先列全部时间，再列按周或月划分的范围。'],
    ['近月新片速选', 'compact', '最近一个月', '把常用的近一个月条件做成可直接选择的行。'],
  ]);

  page('movie-detail', 'library-browse', 'player', [
    ['电影首映海报', 'feature', '剧情简介', '片名、剧照和剧情开头放在同一屏，适合先了解影片。'],
    ['影片资料分栏', 'split', '演员', '片长、剧情及演员分栏，阅读资料时仍能看到观看进度。'],
    ['上次进度续播', 'resume', '继续播放', '把继续播放和已看时长放在一起，直接回到上次停下的位置。'],
  ], { flowByVariant: { A: ['library-browse', 'movie-detail', 'detail-overview'], B: ['library-browse', 'movie-detail', 'actor-detail'] } });
  page('series-detail', 'library-browse', 'season-detail', [
    ['剧集封面预览', 'feature', '选集', '以剧集封面和总季数开场，保留通往选集的入口。'],
    ['按季整理剧集', 'catalog', '第 1 季', '把季标签放在集列表上方，已看、未看状态逐集对齐。'],
    ['直接续看本集', 'resume', '续播第 3 集', '用明确的集号做主动作，省去再次查找上次看到哪集。'],
  ], { flowByVariant: { C: ['library-browse', 'series-detail', 'player'] } });
  page('season-detail', 'series-detail', 'episode-detail', [
    ['本季续集预览', 'spotlight', '第 3 集 · 迟来的信', '先展示观看中的一集，时间进度紧跟集名。'],
    ['逐集进度清单', 'timeline', '第 1 集 · 启程', '按播出次序排列各集，已看完、观看中和未看均可区分。'],
    ['继续当前一集', 'resume', '继续第 3 集', '将续播本集放在列表前，不必重新翻到第三集。'],
  ], { flowByVariant: { C: ['series-detail', 'season-detail', 'player'] } });
  page('episode-detail', 'season-detail', 'player', [
    ['单集剧情预览', 'feature', '本集简介', '剧照下先显示本集剧情开头，同时标明季号和集号。'],
    ['本集观看信息', 'split', '观看进度', '在简介旁对齐本集进度和总时长，便于判断是否继续看。'],
    ['接着播放本集', 'resume', '继续播放', '把当前进度与续播键摆在一起，直接进入本集对应时间点。'],
  ]);
  page('detail-overview', 'movie-detail', 'movie-detail', [
    ['剧情沉浸阅读', 'feature', '剧情', '用片名和年份引入大字号剧情，保留连续阅读空间。'],
    ['类型简介分栏', 'split', '类型', '将题材和影片基本信息放在一侧，让长简介单独成文。'],
    ['集中展开全文', 'focus', '剧情', '打开后直接进入简介正文，收起即可返回原影片。'],
  ]);
  page('actor-detail', 'movie-detail', 'movie-detail', [
    ['人物与代表作', 'feature', '本库作品', '人物名和代表作品共同占据首屏，突出从人到片的入口。'],
    ['演员资料索引', 'index', '人物简介', '先给出演员资料，再按片名和年份整理本库作品。'],
    ['直接查看作品', 'gallery', '山野来信', '把作品海报提到入口位置，方便直接选择下一部影片。'],
  ]);
  page('collection-detail', 'library-collections', 'movie-detail', [
    ['合集封面展', 'gallery', '山野来信', '用集合内影片海报铺开主题，选中封面进入单片。'],
    ['合集片目索引', 'index', '风过沙丘', '片名、年份和题材对齐，方便阅读合集完整内容。'],
    ['整组连续播放', 'focus', '播放合集', '将播放整个合集放在片目之前，同时保留随机播放选择。'],
  ], { flowByVariant: { C: ['library-collections', 'collection-detail', 'player'] } });
  page('playlist-detail', 'library-playlists', 'movie-detail', [
    ['片单开场影片', 'spotlight', '01　山野来信', '用第一部作品开启片单，封面旁展示其播放顺位。'],
    ['调整片单次序', 'editor', '调整顺序', '把序号和片长排成清单，便于核对调整后的播放顺序。'],
    ['依序播放片单', 'focus', '顺序播放', '把顺序播放留作主动作，直接从这份片单开始。'],
  ], { flowByVariant: { C: ['library-playlists', 'playlist-detail', 'player'] } });
  page('media-actions', 'movie-detail', 'pick-playlist', [
    ['影片播放动作', 'spotlight', '从头播放', '以作品为背景展开菜单，先给出从头播放和观看状态。'],
    ['影片操作清单', 'index', '文件信息', '把个人记录、整理影片和查看文件资料的动作分开排。'],
    ['加入常看片单', 'sheet', '加入片单', '将加入片单放在易选位置，下一步直接选择目标片单。'],
  ], { flowByVariant: { A: ['movie-detail', 'media-actions', 'player'], B: ['movie-detail', 'media-actions', 'file-info'] } });
  page('media-rating', 'media-actions', 'movie-detail', [
    ['本片星级评分', 'spotlight', '家庭媒体库', '围绕当前影片展示本地星级，打分时始终能看到归属。'],
    ['按账号对照评分', 'split', 'Trakt', '并排呈现家庭媒体库和 Trakt 的评分及保存状态。'],
    ['就地调整星级', 'sheet', '家庭媒体库', '直接操作选中的账号星级，完成后返回影片详情。'],
  ]);
  page('pick-collection', 'media-actions', 'movie-detail', [
    ['合集封面选择', 'gallery', '山海之间', '通过代表封面选择目标合集，片名仍留在弹层顶部。'],
    ['已有合集清单', 'index', '华语银幕', '现有合集各占一行，并显示其中的影片数量。'],
    ['新建合集入口', 'sheet', '新建合集', '把新建紧邻已有合集，找不到目标时可当场创建。'],
  ]);
  page('pick-playlist', 'media-actions', 'movie-detail', [
    ['片单封面选择', 'gallery', '周末片单', '使用片单代表图帮助识别目标，保留待加入作品的片名。'],
    ['目标片单清单', 'index', '夜间观影', '把片单名称及影片数量按行对齐，避免选错相近名称。'],
    ['新建片单入口', 'sheet', '新建片单', '在已有片单上方提供新建入口，便于临时建单。'],
  ]);
  page('file-info', 'media-actions', 'movie-detail', [
    ['当前版本规格', 'spotlight', '画面', '突出当前版本的分辨率和编码，先辨认正在查看的文件。'],
    ['文件轨道索引', 'index', '声音', '文件名、视频、音轨、字幕及体积按技术字段排列。'],
    ['文件版本快查', 'sidecar', '1080P 版本', '固定版本选择，换到另一文件后继续查看同一组信息。'],
  ]);
  page('metadata-edit', 'media-actions', 'movie-detail', [
    ['影片名称校对', 'spotlight', '影片名称', '将影片名称与当前作品置于首位，编辑前先认清对象。'],
    ['资料分组编辑', 'editor', '影片资料', '把名称、年份和简介按资料分组，标签和图片另设入口。'],
    ['改完直接保存', 'sidecar', '保存修改', '保存入口紧随正在编辑的字段，方便完成单项修正。'],
  ], { flowByVariant: { B: ['media-actions', 'metadata-edit', 'metadata-tags'] } });
  page('artwork-picker', 'metadata-edit', 'metadata-edit', [
    ['候选海报画廊', 'gallery', '候选海报 2', '用大幅候选图比较构图，选中后回到影片资料。'],
    ['当前候选对照', 'split', '当前海报', '让现用海报与候选图并排，方便辨认替换对象。'],
    ['本地海报上传', 'focus', '本地上传', '把本地上传放在入口位置，手头有海报时可直接使用。'],
  ]);
  page('metadata-tags', 'metadata-edit', 'metadata-edit', [
    ['当前标签纵览', 'spotlight', '家庭收藏', '先展示已经赋予影片的标签，避免重复添加。'],
    ['已有候选分组', 'editor', '周末观影', '已选标签与可添加建议分开显示，方便逐项整理。'],
    ['新标签直录', 'focus', '新标签', '首先聚焦新标签输入，完成后紧接保存标签。'],
  ]);
  page('plex-match', 'media-actions', 'movie-detail', [
    ['首选匹配候选', 'spotlight', '山野来信 · 2025', '突出匹配度最高的一项，同时保留年份和类型。'],
    ['同名版本对照', 'split', '山野来信 · 2012', '将两个同名候选的年份、题材和匹配度并排比较。'],
    ['改词重新匹配', 'editor', '查找匹配', '片名和上映年紧邻查找入口，便于修改后再次检索。'],
  ]);
  page('media-delete', 'media-actions', 'movie-detail', [
    ['影片删除确认', 'spotlight', '受影响的文件', '让将被删除的源文件占据最醒目的位置，先确认对象。'],
    ['核对删除范围', 'steps', '受影响的文件', '先查看完整文件路径，再作出保留或删除的决定。'],
    ['保留影片返回', 'sheet', '保留影片', '优先放置保留影片，把删除源文件设为独立动作。'],
  ]);

  page('music-artist', 'library-browse', 'music-album', [
    ['音乐人作品展', 'feature', '山间回声', '以音乐人为主视觉，首张专辑紧随其后，方便进入曲目。'],
    ['唱片分类索引', 'catalog', '单曲与 EP', '把专辑与单曲分栏，并在唱片名称旁标出发行年份。'],
    ['直接播放作品', 'focus', '播放作品', '保留一键播放音乐人作品的主动作，随机播放位于其侧。'],
  ], { flowByVariant: { C: ['library-browse', 'music-artist', 'music-now'] } });
  page('music-album', 'music-artist', 'music-now', [
    ['专辑封面试听', 'feature', '山间邮路', '以专辑封面和首曲开场，保留歌手、年份与曲数。'],
    ['曲序时长索引', 'index', '回程', '按专辑曲序排列歌曲，歌手和单曲时长保持对齐。'],
    ['整张专辑播放', 'focus', '播放整张专辑', '播放整张专辑优先于逐曲选择，保留随机播放入口。'],
  ]);
  page('music-now', 'music-album', 'music-lyrics', [
    ['唱片封面播放', 'feature', '暂停', '让唱片封面占据主视觉，暂停与当前曲目紧邻。'],
    ['播放进度总览', 'dashboard', '播放进度', '将进度、曲目资料和播放列表分区，方便核对当前状态。'],
    ['播放队列直达', 'sidecar', '播放列表', '把队列入口靠近切歌键，直接挑选接下来想听的歌。'],
  ], { flowByVariant: { B: ['music-album', 'music-now', 'music-queue'], C: ['music-album', 'music-now', 'music-queue'] } });
  page('music-lyrics', 'music-now', 'music-now', [
    ['当前歌词聚光', 'spotlight', '把来信投进晚风', '让正在唱的一句占据中央位置，上下句作为阅读参照。'],
    ['歌词逐句阅读', 'timeline', '穿过清晨的山谷', '按演唱顺序显示前后文，用状态区分已唱、在唱和下一句。'],
    ['歌词播放控制', 'compact', '暂停', '将暂停键放在歌词旁，想停在某句时可立即操作。'],
  ]);
  page('music-queue', 'music-now', 'music-now', [
    ['下一首预览', 'spotlight', '回程', '突出即将播放的曲目，并保持正在播放歌曲可见。'],
    ['曲目顺序清单', 'timeline', '山间邮路', '依次展示当前、下一首和后续曲目，歌名与时长对齐。'],
    ['队列随机重排', 'sheet', '随机排序', '把随机排序放在队列操作区，并与清空列表分开。'],
  ]);
  page('music-timer', 'music-now', 'music-now', [
    ['播完本曲停止', 'spotlight', '本曲播完', '以当前歌曲的自然结束作为首选停止时机。'],
    ['停止时长清单', 'timeline', '30 分钟后', '用时间顺序对齐播完本曲、15、30 和 60 分钟。'],
    ['十五分钟快选', 'sheet', '15 分钟后', '将短时定时放在容易选中的位置，适合睡前操作。'],
  ]);
  page('music-mini', 'music-now', 'music-now', [
    ['曲目封面悬条', 'feature', '暂停', '以当前曲目的封面和歌名识别播放内容，并保留暂停。'],
    ['库内播放分栏', 'sidecar', '下一首', '浏览片库时在独立区域显示正在播的歌和切歌动作。'],
    ['随手暂停切歌', 'compact', '暂停', '用紧凑控制条保留暂停和下一首，点歌名展开完整播放器。'],
  ]);

  page('player', 'movie-detail', 'player-settings', [
    ['纯享影片画面', 'feature', '暂停', '只在画面边缘保留进度与暂停，让中部留给影片。'],
    ['播放工具分区', 'dashboard', '更多设置', '把字幕、倍速与更多设置放入独立的控制区。'],
    ['观看字幕直达', 'compact', '字幕', '把字幕提到常用操作位，观看中可直接切换字幕语言。'],
  ], { flowByVariant: { C: ['movie-detail', 'player', 'player-tracks'] } });
  page('player-tracks', 'player', 'player', [
    ['当前语言试听', 'sidecar', '普通话', '保留主画面，在侧栏突出当前音轨及其编码。'],
    ['音轨字幕分栏', 'split', '音轨', '音轨与字幕各自成组，让两个当前选择可以并排核对。'],
    ['字幕查找直达', 'sheet', '查找更多字幕', '把在线查找放在字幕选项之后，当前轨道不合适时可直接继续。'],
  ], { flowByVariant: { C: ['player', 'player-tracks', 'subtitle-search'] } });
  page('subtitle-search', 'player-tracks', 'player', [
    ['首条字幕预览', 'spotlight', '山野来信 · 简体中文', '首先展示与影片同名的字幕，保留格式与来源。'],
    ['按来源查字幕', 'index', '全部来源', '将来源筛选和结果列表分开，方便比较 SRT 与 ASS 版本。'],
    ['先选字幕语言', 'sheet', '语言筛选', '把语言入口放在结果前，先限定语言再回看候选。'],
  ], { flowByVariant: { C: ['player-tracks', 'subtitle-search', 'subtitle-language'] } });
  page('subtitle-language', 'subtitle-search', 'subtitle-search', [
    ['当前字幕语言', 'spotlight', '中文', '先突出当前字幕语言，改选前可以确认原来的条件。'],
    ['双语语言索引', 'index', '英语', '中文语言名和原文在同一行，方便辨认英语及日语。'],
    ['目标语言快选', 'sheet', '日语', '在紧凑选单中直接点选目标语言，返回字幕搜索。'],
  ]);
  page('player-quality', 'player', 'player', [
    ['原画版本预览', 'sidecar', '4K 版本', '在视频旁列出当前文件版本和编码，让画面保持可见。'],
    ['版本画质分栏', 'split', '文件版本', '把更换文件版本与调整播放画质分开呈现。'],
    ['画质档位快切', 'sheet', '1080P', '把目标画质和码率放在同一行，选中后返回播放。'],
  ]);
  page('player-chapters', 'player', 'player', [
    ['当前章节预览', 'spotlight', '03　山间邮局', '优先展示正在播放的章节及其开始时间。'],
    ['影片章节时间轴', 'timeline', '01　片头', '按时间顺序排列每一章，章名和时间码对齐。'],
    ['下一章节直达', 'compact', '04　归家', '将当前章节后的条目放在手边，一步跳转到下个段落。'],
  ]);
  page('player-queue', 'player', 'player', [
    ['下一集预览', 'spotlight', '第 4 集 · 雨停时', '突出下一集，保留当前剧集名称和季度。'],
    ['已看待看队列', 'timeline', '第 3 集 · 迟来的信', '依次显示已看完、正在播放和下一集，便于定位。'],
    ['选集后回播', 'sheet', '返回播放', '队列下方保留返回播放，察看后可立即收起。'],
  ]);
  page('player-settings', 'player', 'player-speed', [
    ['边看边调画面', 'sidecar', '画面缩放', '在播放画面一侧打开设置，先看到画面缩放和现值。'],
    ['观看声音分组', 'dashboard', '声音与字幕', '将观看类以及声音与字幕类设置分开，显示每项当前值。'],
    ['倍速设置直达', 'sheet', '播放速度', '把播放速度放在面板首行，减少常用倍速调整的步骤。'],
  ], { flowByVariant: { A: ['player', 'player-settings', 'player-zoom'], B: ['player', 'player-settings', 'player-sync'] } });
  page('player-speed', 'player-settings', 'player', [
    ['正常速度参照', 'sidecar', '1.0×', '保留视频画面，并让正常速度成为所有倍率的参照。'],
    ['倍速刻度选择', 'timeline', '0.75×', '按从慢到快的顺序排列所有倍率，同时标出当前速度。'],
    ['常用倍速快选', 'sheet', '1.5×', '把常用的加速档做成快捷选择，选中后回到影片。'],
  ]);
  page('player-zoom', 'player-settings', 'player', [
    ['对照原始画幅', 'sidecar', '100%', '在原始画面旁展示当前缩放比例，便于观察裁切。'],
    ['缩放比例刻度', 'timeline', '110%', '按百分比排列缩小、原始和放大，便于逐档比较。'],
    ['一键恢复画幅', 'focus', '恢复原始比例', '将恢复原始比例单独放在常用操作位，快速还原。'],
  ]);
  page('player-sleep', 'player-settings', 'player', [
    ['本集片尾停止', 'spotlight', '本集结束', '先呈现按本集片尾停止的选项，适合看完就休息。'],
    ['定时时长对照', 'timeline', '30 分钟后', '按时长排列停止时间，并与本集结束条件区分。'],
    ['短时停播快选', 'sheet', '15 分钟后', '将短时间的停止选项放在靠前位置，便于睡前点选。'],
  ]);
  page('player-sync', 'player-settings', 'player', [
    ['边看边校字幕', 'sidecar', '字幕时间', '调整时仍能参照影片口型和字幕，当前偏移保持可见。'],
    ['提前延后对照', 'split', '延后', '提前和延后分置偏移值两侧，调整方向容易辨认。'],
    ['同步偏移复位', 'focus', '恢复同步', '突出恢复同步，校准过头时可一步回到零偏移。'],
  ]);
  page('player-skip', 'player-settings', 'player', [
    ['片头片尾时间轴', 'timeline', '片头结束时间', '在同一时间线上标出片头边界及距片尾的时间。'],
    ['逐项编辑时点', 'editor', '距结尾多长算片尾', '按片头和片尾分组填写边界，明确设置作用于整部剧。'],
    ['直接保存剧集', 'sheet', '保存设置', '固定保存入口，校正一项后将设置应用到当前剧集。'],
  ]);
  page('player-skip-prompt', 'player', 'player', [
    ['画角跳过提示', 'sidecar', '跳过片头', '在画面边缘提示可以跳过片头，剧情主体保持可见。'],
    ['片头阶段说明', 'timeline', '跳过片头', '将片头时段与跳过动作关联起来，说明此刻可跳过什么。'],
    ['一键跳过片头', 'focus', '跳过片头', '在可跳过的时间内突出唯一操作，便于遥控或触屏选择。'],
  ]);
  page('player-next', 'player', 'player', [
    ['下一集片名预告', 'spotlight', '即将自动播放', '突出下一集名称，倒计时随预告显示。'],
    ['连播倒计时说明', 'timeline', '取消连播', '对齐剩余秒数、自动播放和取消选择，便于判断时间。'],
    ['立即播放下集', 'focus', '立即播放', '把立即播放做成首要操作，直接跳过等待。'],
  ]);
  page('player-still', 'player', 'player', [
    ['当前剧集提醒', 'spotlight', '继续观看', '将正在看的剧名和继续观看放在一起，保留观看语境。'],
    ['暂停继续对照', 'split', '现在暂停', '并列继续和暂停，并附上进度将会保留的说明。'],
    ['继续观看确认', 'focus', '继续观看', '默认聚焦继续观看，需要接着看时可立即确认。'],
  ]);
  page('player-locked', 'player', 'player', [
    ['画角锁屏标记', 'sidecar', '解锁屏幕', '只在边缘保留锁形标记，把中部画面留给视频。'],
    ['解锁操作指引', 'steps', '解锁屏幕', '将轻点锁形图标和再次确认解锁拆成两步展示。'],
    ['直接确认解锁', 'focus', '解锁屏幕', '显示锁屏提示时突出解锁位置，方便恢复触控。'],
  ]);
  page('player-unavailable', 'player', 'player', [
    ['备用片源预览', 'spotlight', '1080P 版本', '首先说明还有可用的备用文件，并标出其清晰度。'],
    ['版本故障与选择', 'split', '返回影片', '把当前文件的失败说明、备用版本及返回影片并列。'],
    ['切换备用版本', 'focus', '使用此版本', '确认使用备用版本后直接重新播放，减少回片库找片的步骤。'],
  ], { flowByVariant: { B: ['player', 'player-unavailable', 'movie-detail'] } });
  page('player-danmaku', 'player', 'player', [
    ['弹幕画面预览', 'sidecar', '画面占用', '把覆盖范围和不透明度放在影片旁，便于看清画面占用。'],
    ['弹幕显示参数', 'editor', '字体大小', '将字体大小、不透明度和滚动速度按参数列出。'],
    ['弹幕总开关', 'sheet', '显示弹幕', '总开关位于首行，想暂时关弹幕时无需查找其他参数。'],
  ]);
  page('player-danmaku-filter', 'player-danmaku', 'player', [
    ['弹幕类型预览', 'sidecar', '滚动弹幕', '在画面旁列出各类弹幕，边看边判断要屏蔽哪种。'],
    ['类型关键词分组', 'editor', '屏蔽词', '将按类型屏蔽与输入屏蔽词分区，各组操作互不混淆。'],
    ['直接添加屏蔽词', 'focus', '添加屏蔽词', '输入框紧邻添加动作，快速隐藏不想看到的词。'],
  ]);
  page('player-danmaku-source', 'player-danmaku', 'player', [
    ['当前弹幕来源', 'spotlight', '正在使用', '优先显示正在使用的剧名和集号，确认弹幕是否对集。'],
    ['剧名季集对照', 'split', '春日列车（第 1 季）', '当前来源与候选季度并排，便于按集核对。'],
    ['立即重新匹配', 'focus', '重新匹配', '将重新匹配置于当前来源旁，发现错集时可立即更换。'],
  ]);
  page('player-audio-output', 'player-settings', 'player', [
    ['当前输出设备', 'sidecar', '跟随系统', '在播放画面旁标出当前声音输出及是否跟随系统。'],
    ['声音设备索引', 'index', '内置扬声器', '把本机和外接输出逐行列出，设备用途随名称显示。'],
    ['外接音响快切', 'sheet', 'HDMI', '将 HDMI 输出作为直接选择，方便切到外接播放设备。'],
  ]);
  page('player-channels', 'player-settings', 'player', [
    ['原声道播放', 'sidecar', '保留原声道', '先突出保留原声道，调整时仍能参照当前播放画面。'],
    ['声道设备对照', 'index', '最多 5.1 声道', '按声道列出适用音响，帮助辨认多声道和双声道。'],
    ['立体声直达', 'sheet', '立体声', '把双声道选项放在易选位置，便于切换到普通扬声器。'],
  ]);
  page('player-shaders', 'player-settings', 'player', [
    ['原始画面对照', 'sidecar', '原始画面', '在画面旁保留原始模式，便于对照当前增强效果。'],
    ['增强方案索引', 'index', 'Anime4K Fast A', '将动画增强、图像缩放和原始画面按用途分别列出。'],
    ['导入自定义效果', 'sheet', '导入着色器', '导入入口紧接已有方案，便于使用本地着色器。'],
  ]);
  page('player-hdr', 'player-settings', 'player', [
    ['播放器映射预览', 'sidecar', '播放器', '把播放器映射选项贴在画面一侧，便于观察当前播放。'],
    ['色调处理对照', 'split', '系统合成器', '把系统合成器与播放器并列，说明分别由谁处理色调。'],
    ['系统映射快选', 'sheet', '系统合成器', '将交给系统处理作为直接选择，选定即可返回影片。'],
  ]);
  page('player-performance', 'player', 'player', [
    ['边播边看统计', 'sidecar', '流畅度', '保留播放画面，在边侧突出丢帧和缓冲数据。'],
    ['音画诊断总览', 'dashboard', '视频与音频', '拆分视频、音频和缓冲指标，方便同时对照多项数据。'],
    ['当前播放速查', 'compact', '播放状态', '将播放方式、帧率和丢帧压成短行，快速读取后关闭。'],
  ]);
  page('player-mac-pip', 'player', 'player', [
    ['小窗播放状态', 'spotlight', '正在小窗播放', '在原播放器中突出小窗状态，交代影片正在其他窗口播放。'],
    ['小窗去向说明', 'split', '山野来信 · 通过画中画窗口继续观看', '将片名和画中画去向分开展示，方便从主窗口确认状态。'],
    ['原窗口占位', 'compact', '正在小窗播放', '把占位提示压成简短状态，将观看注意力留在小窗。'],
  ]);
})();
