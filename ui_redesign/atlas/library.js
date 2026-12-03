/* TTPlay 客户端图册。片名、人物、时长和文件夹为演示内容。 */
(() => {
  const all = ['phone', 'tablet', 'desktop', 'tv'];
  const large = ['tablet', 'desktop', 'tv'];
  const touch = ['phone', 'tablet'];
  const items = [];
  let group;
  function page(id, title, source, kind, before, after, notes, devices = all, extra = {}) {
    items.push({ id, group, title, source: 'lib/' + source, kind, before, after, notes, devices, ...extra });
  }
  function rows(...items) {
    return items.map(item => {
      const [name, value = ''] = item.split('|');
      return [name, value];
    });
  }
  const browse = 'screens/libraries/tabs/library_browse_tab.dart';
  const media = 'screens/media_detail_screen.dart';
  const catalog = 'screens/catalog_item_detail_screen.dart';
  const movieRows = rows('山野来信|2025 · 剧情', '落日渡口|2024 · 公路', '春日列车|2026 · 剧情', '雨夜回声|2025 · 悬疑', '粉墨人间|2024 · 戏曲', '风过沙丘|2025 · 冒险', '海岸灯塔|2026 · 纪录');
  const hubRows = rows('落日渡口|剩余 38 分钟', '春日列车|第 3 集', '雨夜回声|第 2 集', '粉墨人间|剩余 21 分钟');
  const libraryTabs = ['推荐', '浏览', '合集', '播放列表', '类型'];
  group = '首页与探索';
  page('home', '首页', 'screens/discover_screen.dart', 'home',
    { title: '首页', hero: '山野来信', hint: '剧情 · 电影 · 剩余 53 分钟', actions: ['播放'], sections: ['继续观看', '最近添加'], rows: hubRows },
    { title: '首页', hero: '山野来信', hint: '家庭电影库 · 已看到 37:18，全片 90 分钟', actions: ['继续播放', '影片详情'], sections: ['接着看', '最近入库'], rows: hubRows },
    '续播卡同时给出片名、进度和播放动作。手机从媒体库进入，平板和桌面保留首页频道，电视将片名与遥控焦点对齐。',
    all, { sources: ['lib/screens/phone/phone_library_screen.dart', 'lib/navigation/navigation_tabs.dart'], overrides: {
      phone: { before: { title: 'TTPlay', hero: '山野来信', tabs: ['全部', '电影', '剧集'], hint: '继续观看 · 37:18 / 1:30:00', actions: ['播放', '下载', '账号菜单'], sections: ['最近添加'], rows: hubRows }, after: { title: '媒体库', tabs: ['全部', '电影', '剧集'], sections: ['接着看', '最近入库'], actions: ['继续播放', '影片详情'] } },
      tv: { before: { hint: '焦点影片 · 剧情 · 电影', sections: ['继续观看', '最近添加'] }, after: { hint: '家庭电影库 · 剩余 53 分钟', actions: ['继续播放', '查看详情'], sections: ['接着看', '最近入库'] } }
    }});
  page('home-empty', '首页 · 首次入库', 'screens/discover_screen.dart', 'list',
    { title: '暂无可用内容', hint: '添加媒体到你的媒体库', actions: ['添加挂载'] },
    { title: '把第一部影片加入媒体库', hint: '连接储存影片的文件源，扫描完成后就能在这里继续观看。', actions: ['添加文件源'] },
    '在挂载为空且允许添加时直接显示下一步，避免把首次使用和服务器故障混为一谈。电视的普通空库状态保留提示。',
    all, { overrides: {
      phone: { before: { title: '欢迎使用 TTPlay', hint: '暂未挂载任何文件源，添加后即可自动生成海报墙', actions: ['添加媒体源'] } },
      tablet: { before: { title: '暂无可用内容', hint: '添加媒体到你的媒体库', actions: [] } },
      tv: { before: { title: '暂无可用内容', hint: '添加媒体到你的媒体库', actions: [] }, after: { title: '媒体库里还没有影片', hint: '请先添加内容，完成后回到首页刷新。', actions: ['刷新'] } }
    }});
  page('phone-category', '媒体库 · 主库分类', 'screens/phone/phone_library_screen.dart', 'grid',
    { title: 'TTPlay', tabs: ['全部', '电影', '剧集'], rows: movieRows, actions: ['媒体库选项', '下载', '账号菜单'] },
    { title: '我的电影', tabs: ['全部', '电影', '剧集'], rows: movieRows, actions: ['筛选与排序', '下载'] },
    '手机点选主库分类后直接进入海报墙。保留顶部切库位置，在筛选入口显示当前条件。', ['phone']);
  page('hub-detail', '推荐栏目 · 查看全部', 'screens/hub_detail_screen.dart', 'grid',
    { title: '最近添加', rows: movieRows, actions: ['排序'] },
    { title: '最近入库', hint: '家庭电影库', rows: movieRows, tabs: ['入库时间', '片名', '年份', '评分'] },
    '把当前栏目和排序依据放在海报墙上方。探索目录栏目只提供其支持的排序维度。');
  page('search', '搜索 · 媒体与演员', 'screens/search_screen.dart', 'search',
    { title: '搜索', hint: '输入片名、演员或关键词', tabs: ['全部', '电影', '剧集', '人物'], rows: rows('山野来信|电影 · 2025', '山野来信 幕后记|剧集 · 家庭收藏', '林野|人物 · 演员') },
    { title: '搜索媒体库', hint: '山野', tabs: ['全部', '电影', '剧集', '人物'], rows: rows('山野来信|电影 · 2025 · 家庭电影库', '山野来信 幕后记|剧集 · 家庭收藏', '林野|演员 · 相关作品') },
    '沿用跨库混合结果与动态类型筛选，副标题同时保留年份和来源，便于识别同名片。');
  page('search-idle', '搜索 · 输入前', 'screens/search_screen.dart', 'search',
    { title: '搜索', hint: '搜索你的媒体', sections: ['输入片名、演员或关键词'] },
    { title: '搜索媒体库', hint: '搜片名、剧名、演员', sections: ['输入后在已连接的媒体库中查找'] },
    '先说明可搜索的对象及范围，电视遥控器进入时让输入框首先获得焦点。');
  page('search-empty', '搜索 · 无结果', 'screens/search_screen.dart', 'search',
    { title: '搜索', hint: '北岸来信', sections: ['没有搜索结果', '请尝试其他搜索词'] },
    { title: '没有找到「北岸来信」', hint: '北岸来信', sections: ['试试去掉年份，或输入主演姓名'], actions: ['修改关键词'] },
    '无结果时保留原词，无需重新输入长中文片名。');
  page('explore', '探索 · 目录推荐', 'screens/explore_screen.dart', 'home',
    { title: '探索', hero: '落日渡口', hint: '来自已连接的目录服务', sections: ['热门电影', '热门剧集'], rows: movieRows, actions: ['切换来源', '搜索', '刷新'] },
    { title: '探索', hero: '落日渡口', hint: '目录推荐 · 公路电影', tabs: ['电影', '剧集'], sections: ['热门电影', '正在热播'], rows: movieRows, actions: ['查看作品', '切换来源'] },
    '来源随账号接入的目录服务而变。电脑和平板在页内检索，电视从独立搜索页返回当前横排。手机固定导航没有探索频道。', large);
  page('catalog-search', '探索 · 搜索目录', 'screens/catalog_search_screen.dart', 'search',
    { title: '搜索目录', hint: '在当前来源中搜索', rows: rows('落日渡口|电影 · 2024', '渡口往事|电影 · 2022') },
    { title: '在目录中搜索', hint: '渡口', rows: rows('落日渡口|2024 · 公路 · 电影', '渡口往事|2022 · 剧情 · 电影'), actions: ['切换关键词'] },
    '电视使用独立搜索路由。平板、桌面在探索页内呈现同一状态，片库搜索与外部目录搜索分别标清范围。', large,
    { sources: ['lib/screens/explore_screen.dart'], overrides: { desktop: { before: { title: '探索', hint: '在当前目录中搜索' } }, tablet: { before: { title: '探索', hint: '在当前目录中搜索' } } } });
  page('catalog-detail', '探索 · 作品详情', catalog, 'detail',
    { title: '作品详情', hero: '落日渡口', hint: '2024 · 公路 · 电影', rows: rows('片库匹配|家庭电影库', '评分|8.1', '影片资料|中国大陆 · 普通话'), sections: ['演员', '相似作品'], actions: ['加入待看', '预告片'] },
    { title: '作品详情', hero: '落日渡口', hint: '2024 · 电影 · 公路 · 106 分钟', rows: rows('可观看|家庭电影库已收录', '演员|方宁、陆原', '来源评分|8.1 分'), sections: ['演员与主创', '相似作品'], actions: ['进入媒体库', '加入待看'] },
    '把是否入库与可播放来源放在简介前，外部评分、链接和推荐留在下方。具体操作取决于目录来源。', large);
  page('catalog-request', '探索 · 申请入库', 'widgets/seerr_request_sheet.dart', 'form',
    { title: '申请媒体', fields: rows('请求 4K|关闭', '季|全部季度', '目标服务器|家庭影库', '质量配置|高清', '根目录|剧集'), actions: ['申请'] },
    { title: '申请《春日列车》', hint: 'Seerr · 选择所需季度', fields: rows('申请范围|第 1 季 · 8 集', '清晰度|高清', '目标服务器|家庭影库'), rows: rows('高级设置|根目录、标签、语言配置'), actions: ['提交申请'] },
    '将可申请的季、已入库的季和清晰度放在一起。只有关联 Seerr 且账号具备申请权限时提供入口。', large);
  group = '媒体库';
  page('library-browse', '媒体库 · 浏览', browse, 'grid',
    { title: '电影', tabs: libraryTabs, rows: movieRows, actions: ['分组', '筛选', '排序'] },
    { title: '家庭电影库', tabs: libraryTabs, hint: '全部影片 · 最近入库优先', rows: movieRows, actions: ['筛选', '入库时间'] },
    '保留片库、浏览标签与排序三层关系。外接库可显示完整标签；共享库只列浏览、播放列表，待刮削库只列浏览。');
  page('library-recommended', '媒体库 · 推荐', 'screens/libraries/tabs/library_recommended_tab.dart', 'home',
    { title: '推荐', tabs: libraryTabs, sections: ['最近添加', '继续观看'], rows: hubRows },
    { title: '家庭电影库', tabs: libraryTabs, hero: '雨夜回声', hint: '本库精选 · 悬疑', sections: ['继续观看', '本库新片'], rows: hubRows },
    '推荐只展示当前片库服务返回的栏目。电视选中海报后关联背景与摘要，触控端优先留出横滑空间。');
  page('library-collections', '媒体库 · 合集', 'screens/libraries/tabs/library_collections_tab.dart', 'grid',
    { title: '合集', tabs: libraryTabs, rows: rows('山海之间|3 部影片', '华语银幕|6 部影片', '镜头里的四季|4 部影片') },
    { title: '我的合集', tabs: libraryTabs, rows: rows('山海之间|3 部 · 山野来信等', '华语银幕|6 部 · 粉墨人间等', '镜头里的四季|4 部 · 春日列车等') },
    '让合集数量与代表作在标题下同时可见。共用外接片库的标签结构，手机主库分类沿用浏览页。');
  page('library-genres', '媒体库 · 类型', 'screens/libraries/tabs/library_genres_tab.dart', 'grid',
    { title: '类型', tabs: libraryTabs, rows: rows('剧情|', '纪录|', '悬疑|', '冒险|', '动画|', '喜剧|') },
    { title: '按类型找片', tabs: libraryTabs, rows: rows('剧情|查看本库剧情片', '纪录|查看本库纪录片', '悬疑|查看本库悬疑片', '冒险|查看本库冒险片') },
    '保留点选类型后切换至带条件的浏览页。仅电影库和剧集库提供这个标签。');
  page('library-playlists', '媒体库 · 播放列表', 'screens/libraries/tabs/library_playlists_tab.dart', 'grid',
    { title: '播放列表', tabs: libraryTabs, rows: rows('周末片单|4 项', '夜间观影|5 项', '全家一起看|3 项') },
    { title: '我的片单', tabs: libraryTabs, rows: rows('周末片单|4 部 · 山野来信等', '夜间观影|5 部 · 雨夜回声等', '全家一起看|3 部 · 春日列车等') },
    '视频片单保留封面与条目数；音乐库同一标签展示音频片单并采用方形封面。');
  page('library-pending', '媒体库 · 待刮削', browse, 'files',
    { title: '待刮削', rows: rows('Riverside.2024.mkv|待匹配', 'Train.S01E03.mkv|待匹配'), actions: ['重新刮削', '刮削设置'] },
    { title: '待识别的影片', hint: '2 个文件未取得海报与片名', rows: rows('Riverside.2024.mkv|电影 · 等待重新匹配', 'Train.S01E03.mkv|剧集 · 等待重新匹配'), actions: ['重新刮削', '刮削设置'] },
    '将原始文件名与待识别状态并列。批量重试与刮削设置的可用性取决于来源和账号权限。');
  page('library-folders', '媒体库 · 文件夹分组', 'screens/libraries/folder_tree_view.dart', 'files',
    { title: '文件夹', rows: rows('家庭电影|文件夹', '华语影片|文件夹', '山野来信.mkv|视频'), actions: ['展开文件夹'] },
    { title: '按文件夹浏览', hint: '家庭影库 / 电影', rows: rows('家庭电影|文件夹', '华语影片|文件夹', '山野来信.mkv|视频文件'), actions: ['上一级'] },
    '保留文件层级和返回路径。仅对支持文件夹分组、且并非共享库的来源展示该视图。');
  page('library-picker', '媒体库 · 快速切库', 'screens/libraries/library_quick_picker_sheet.dart', 'choice',
    { title: '媒体库', rows: rows('电影|家庭服务器', '剧集|家庭服务器', '纪录片|客厅影音') },
    { title: '切换媒体库', rows: rows('家庭电影|当前媒体库 · 家庭服务器', '家庭剧集|家庭服务器', '纪录片|客厅影音'), hint: '选择后返回所选库' },
    '长按导航中的媒体库入口调出快速选择器，同名库旁显示服务器名，当前库提供选中标记。');
  page('browse-options', '浏览选项', browse, 'choice',
    { title: '媒体库选项', rows: rows('分组|电影', '筛选|2', '排序|标题') },
    { title: '浏览设置', rows: rows('显示内容|电影', '筛选条件|剧情、2025 年', '排列方式|片名 · 升序') },
    '在选项入口直接预览已选条件和排列方向。客户端随具体库能力展示可用项。');
  page('browse-group', '浏览 · 分组', browse, 'choice',
    { title: '分组', rows: rows('剧集|选中', '季|', '集|', '文件夹|') },
    { title: '按什么方式浏览', hint: '家庭剧集库', rows: rows('按剧名|当前 · 每部剧显示一张封面', '按季|每季显示一张封面', '按单集|直接找某一集', '按文件夹|使用来源的目录结构') },
    '给剧集、季、集补充不同的浏览粒度；电影和音乐库使用各自支持的分组。');
  page('browse-sort', '浏览 · 排序', 'screens/libraries/sort_bottom_sheet.dart', 'choice',
    { title: '排序方式', rows: rows('标题|升序 / 降序', '年份|升序 / 降序', '添加日期|升序 / 降序', '评分|升序 / 降序') },
    { title: '排列顺序', rows: rows('入库时间|最近入库在前', '片名|按标题排序', '上映年份|最新上映在前', '评分|高分在前'), actions: ['升序', '降序'] },
    '将上下箭头转为看得懂的顺序，来源返回的字段和方向继续决定可选范围。');
  page('browse-filters', '浏览 · 条件筛选', 'screens/libraries/filters_bottom_sheet.dart', 'settings',
    { title: '筛选', rows: rows('类型|剧情', '年份|不限', '标题|不限', '添加日期|不限'), actions: ['清除全部'] },
    { title: '筛选影片', hint: '当前条件 · 类型为剧情', rows: rows('类型|剧情', '年份|全部年份', '标题|不限', '入库时间|不限'), actions: ['重置筛选', '查看影片'] },
    '保留按来源动态生成的筛选字段和多条件组合，返回时把生效条件显示在影片列表顶部。');
  page('filter-values', '筛选 · 多选值', 'screens/libraries/filters/filter_value_page.dart', 'choice',
    { title: '类型', rows: rows('剧情|已选', '悬疑|', '冒险|', '纪录|') },
    { title: '选择影片类型', hint: '已选 1 项', rows: rows('剧情|已选', '悬疑|未选', '冒险|未选', '纪录|未选'), actions: ['查看结果'] },
    '把选中的值与集合关系留在同一层。项目可选值由当前片库提供。');
  page('filter-text', '筛选 · 文本匹配', 'screens/libraries/filters/filter_text_page.dart', 'form',
    { title: '标题', fields: rows('标题|山野'), rows: rows('包含|已选', '不包含|', '开头为|', '结尾为|') },
    { title: '按片名筛选', fields: rows('关键词|山野', '匹配方式|包含该词'), rows: rows('匹配示例|山野来信'), actions: ['应用'] },
    '把文本与匹配方式组成一句可读条件，服务端支持的运算符决定实际选项。');
  page('filter-range', '筛选 · 数值范围', 'screens/libraries/filters/filter_range_page.dart', 'form',
    { title: '时长', fields: rows('从|60 分钟', '到|120 分钟') },
    { title: '按片长筛选', fields: rows('最短片长|60 分钟', '最大片长|120 分钟'), hint: '可只填写一端', actions: ['应用范围'] },
    '在两个边界旁保留单位，同时支持只有起点或只有终点的范围。');
  page('filter-date', '筛选 · 日期范围', 'screens/libraries/filters/filter_range_page.dart', 'choice',
    { title: '添加日期', rows: rows('不限|', '最近一周|', '最近一个月|', '一个月以前|') },
    { title: '按入库时间筛选', rows: rows('全部时间|当前', '最近一周|一周内入库', '最近一个月|一个月内入库', '一个月以前|更早入库') },
    '以相对时间表达最近或早于某日两个方向。');
  group = '影片与剧集';
  page('movie-detail', '电影详情', media, 'detail',
    { title: '电影详情', hero: '山野来信', hint: '2025 · 90 分钟 · 剧情', actions: ['播放', '标记已看', '更多'], rows: rows('简介|一封来信，把远行的女儿带回山村。', '演员|林野、方宁'), sections: ['演员', '花絮', '相似作品'] },
    { title: '电影详情', hero: '山野来信', hint: '2025 · 中国大陆 · 剧情 · 90 分钟', actions: ['继续播放', '从头播放', '更多'], rows: rows('观看进度|已看到 37:18', '剧情简介|一封来信，把远行的女儿带回山村。', '演员|林野、方宁'), sections: ['演职员', '预告与花絮', '相似作品'] },
    '有观看记录时，主按钮直接说明续播动作。移动端留出拇指操作区，电视把按钮和横排内容放在相邻焦点层。');
  page('series-detail', '剧集详情', media, 'detail',
    { title: '剧集详情', hero: '春日列车', hint: '2026 · 剧情 · 2 季', sections: ['集', '演员', '花絮'], tabs: ['第 1 季', '第 2 季'], rows: rows('S01E01 启程|42 分钟', 'S01E02 站台|43 分钟', 'S01E03 迟来的信|41 分钟'), actions: ['播放', '更多'] },
    { title: '剧集详情', hero: '春日列车', hint: '2026 · 剧情 · 2 季', actions: ['续播第 3 集', '选集'], tabs: ['第 1 季', '第 2 季'], sections: ['选集', '演职员'], rows: rows('第 1 集 · 启程|已看完', '第 2 集 · 站台|已看完', '第 3 集 · 迟来的信|已看到 12:06') },
    '季与集连续显示，选集时保留已看和看到一半两种状态。后端指定平铺时直接呈现分集。');
  page('season-detail', '季度详情与选集', media, 'queue',
    { title: '春日列车 · 第 1 季', rows: rows('S01E01 启程|42 分钟', 'S01E02 站台|43 分钟', 'S01E03 迟来的信|41 分钟'), actions: ['播放', '更多'] },
    { title: '第 1 季 · 春日列车', hint: '8 集 · 上次看到第 3 集', rows: rows('第 1 集 · 启程|已看完', '第 2 集 · 站台|已看完', '第 3 集 · 迟来的信|12:06 / 41:00', '第 4 集 · 雨停时|未观看'), actions: ['继续第 3 集'] },
    '单季来源和按季分组的浏览结果可以打开季详情。以集号为首列，进度与片长放在同一行。');
  page('episode-detail', '单集详情', media, 'detail',
    { title: '迟来的信', hero: '春日列车', hint: 'S01E03 · 41 分钟', rows: rows('简介|一封邮戳模糊的信出现在列车上。'), sections: ['演员'], actions: ['播放', '更多'] },
    { title: '第 3 集 · 迟来的信', hero: '春日列车', hint: '第 1 季 · 第 3 集 · 41 分钟', rows: rows('本集简介|一封邮戳模糊的信出现在列车上。', '观看进度|已看到 12:06'), actions: ['继续播放', '返回剧集'] },
    '详细标明剧名、季号、集号，让从全局搜索或下载进入的用户知道当前所处位置。');
  page('detail-overview', '作品资料与完整简介', 'widgets/media_details_sheet.dart', 'list',
    { title: '山野来信', hint: '剧情 · 2025 · 90 分钟', rows: rows('简介|常年在外的林青收到父亲的信，沿旧邮路返回山村。在途中，她认识了替乡亲们收发信件的邮递员。') },
    { title: '剧情简介', hint: '山野来信 · 2025 · 90 分钟', rows: rows('剧情|常年在外的林青收到父亲的信，沿旧邮路返回山村。在途中，她认识了替乡亲们收发信件的邮递员。', '类型|剧情') },
    '手机、平板及桌面在详情页原位展开简介，电视按确定键打开完整资料面板。长段落采用适合中文阅读的行宽。',
    all, { sources: ['lib/widgets/collapsible_text.dart', 'lib/screens/media_detail_screen.dart'] });
  page('actor-detail', '演员资料与作品', 'screens/actor_media_screen.dart', 'detail',
    { title: '林野', hero: '林野', hint: '演员', rows: rows('出生地|杭州', '个人简介|从舞台表演进入电影行业。', '山野来信|演员 · 2025', '落日渡口|演员 · 2024') },
    { title: '演员资料', hero: '林野', hint: '演员 · 杭州', sections: ['本库作品'], rows: rows('山野来信|2025 · 剧情', '落日渡口|2024 · 公路', '人物简介|从舞台表演进入电影行业。') },
    '把演员页作为继续找片的入口，优先显示本库作品，传记和出生资料在有数据时展开。');
  page('collection-detail', '合集详情', 'screens/collection_detail_screen.dart', 'grid',
    { title: '山海之间', hint: '3 项', rows: [movieRows[0], movieRows[5], movieRows[6]], actions: ['播放', '随机播放', '更多'] },
    { title: '山海之间', hint: '3 部影片 · 家庭电影库', rows: [movieRows[0], movieRows[5], movieRows[6]], actions: ['播放合集', '随机播放'] },
    '以同一张合集封面和片名串联入口与详情；把删除等管理操作收在次级菜单。');
  page('playlist-detail', '片单详情与排序', 'screens/playlist/playlist_detail_screen.dart', 'queue',
    { title: '周末片单', hint: '4 项', rows: movieRows.slice(0, 4), actions: ['播放', '随机播放', '更多'] },
    { title: '周末片单', hint: '4 部影片 · 按下列顺序播放', rows: rows('01　山野来信|90 分钟', '02　落日渡口|106 分钟', '03　春日列车|42 分钟', '04　雨夜回声|45 分钟'), actions: ['顺序播放', '调整顺序'] },
    '普通片单用序号表达播放顺序。智能片单、只读来源依其已有能力展示管理动作。');
  page('media-actions', '影片操作菜单', 'widgets/media_context_menu.dart', 'choice',
    { title: '山野来信', rows: rows('从头播放|', '标记为已看|', '评分|', '添加到播放列表|', '文件信息|') },
    { title: '山野来信', rows: rows('从头播放|忽略本次观看进度', '标记为已看|更新观看状态', '加入片单|存入现有或新片单', '评分|记录个人评价', '文件信息|版本、轨道和编码') },
    '按观看、整理、管理的使用频率排列项目。菜单随条目类型、服务能力与权限调整。');
  page('media-rating', '作品评分', 'widgets/rating_bottom_sheet.dart', 'choice',
    { title: '评分', rows: rows('Plex|★★★★☆', 'Trakt|★★★★☆') },
    { title: '为《山野来信》评分', rows: rows('家庭媒体库|★★★★☆ · 4 星', 'Trakt|★★★★☆ · 已保存'), hint: '按账号分别保存' },
    '将个人评价与外部评分分开，并标明保存位置；只支持收藏的媒体服务展示收藏开关。');
  page('pick-collection', '添加到合集', 'widgets/collection_picker_dialog.dart', 'choice',
    { title: '选择合集', rows: rows('新建|', '山海之间|3 项', '华语银幕|6 项'), actions: ['取消'] },
    { title: '把《山野来信》加入合集', rows: rows('山海之间|3 部影片', '华语银幕|6 部影片'), actions: ['新建合集', '取消'] },
    '把操作对象留在标题中，区分加入已有合集与创建新合集。');
  page('pick-playlist', '添加到片单', 'widgets/collection_picker_dialog.dart', 'choice',
    { title: '选择播放列表', rows: rows('新建|', '周末片单|4 项', '夜间观影|5 项'), actions: ['取消'] },
    { title: '把《山野来信》加入片单', rows: rows('周末片单|4 部影片', '夜间观影|5 部影片'), actions: ['新建片单', '取消'] },
    '选择时提前说明将写入哪份片单。媒体来源必须支持播放列表写入。');
  page('file-info', '影片文件信息', 'widgets/file_info_bottom_sheet.dart', 'list',
    { title: '文件信息', tabs: ['版本 1', '版本 2'], rows: rows('文件|山野来信.mkv', '视频|HEVC · 3840 × 2160', '音频|普通话 · AAC', '字幕|简体中文 · SRT', '大小|8.2 GB') },
    { title: '文件与轨道', hint: '山野来信 · 家庭电影库', tabs: ['4K 版本', '1080P 版本'], rows: rows('文件名|山野来信.mkv', '画面|4K · HEVC', '声音|普通话 · AAC', '字幕|简体中文 · SRT', '文件大小|8.2 GB') },
    '用常用画质称呼标记版本，同时保留码流、文件和附件等可用于排查问题的原始信息。');
  page('metadata-edit', '编辑媒体资料', 'screens/metadata_edit_screen.dart', 'form',
    { title: '编辑元数据', sections: ['基本信息', '标签', '图片', '高级设置'], fields: rows('标题|山野来信', '排序标题|山野来信', '年份|2025', '摘要|一封来信，把远行的女儿带回山村。'), actions: ['保存'] },
    { title: '编辑《山野来信》', tabs: ['影片资料', '标签', '图片', '高级'], fields: rows('影片名称|山野来信', '排序名称|山野来信', '上映年份|2025', '剧情简介|一封来信，把远行的女儿带回山村。'), actions: ['保存修改'] },
    '把一般资料、标签和图片分区；高级字段由 Plex 或 Jellyfin 适配器按条目类型提供，入口需要编辑权限。');
  page('artwork-picker', '编辑资料 · 选择图片', 'screens/metadata_edit_screen.dart', 'grid',
    { title: '选择海报', rows: rows('海报 1|已选', '海报 2|候选', '海报 3|候选'), actions: ['从网址添加', '上传文件'] },
    { title: '更换《山野来信》海报', rows: rows('当前海报|正在使用', '候选海报 2|竖版', '候选海报 3|竖版'), actions: ['从网址导入', '本地上传'] },
    '将当前使用的图片单独标识。网址导入、上传和返回的图片类型依服务器能力呈现。');
  page('metadata-tags', '编辑资料 · 标签', 'widgets/tag_edit_dialog.dart', 'form',
    { title: '标签', fields: rows('添加标签|输入标签'), rows: rows('华语|已添加', '家庭收藏|已添加'), actions: ['取消', '保存'] },
    { title: '整理影片标签', fields: rows('新标签|输入后加入'), rows: rows('华语|已选', '家庭收藏|已选', '周末观影|可添加'), actions: ['保存标签'] },
    '输入、已有标签和自动建议分层，避免把输入中的文字误认作已保存标签。');
  page('plex-match', 'Plex · 修正媒体匹配', 'screens/plex_match_screen.dart', 'search',
    { title: '修正匹配', hint: '山野来信', fields: rows('标题|山野来信', '年份|2025'), rows: rows('山野来信（2025）|98%', '山野来信（2012）|76%'), actions: ['搜索'] },
    { title: '为影片查找匹配', hint: '山野来信', fields: rows('片名|山野来信', '上映年|2025'), rows: rows('山野来信 · 2025|匹配度 98% · 剧情', '山野来信 · 2012|匹配度 76% · 纪录'), actions: ['查找匹配'] },
    '在候选结果中同时呈现年份、摘要与匹配度。该入口来自支持匹配操作的 Plex 媒体。');
  page('media-delete', '删除源文件确认', 'widgets/media_context_menu.dart', 'overlay',
    { title: '从服务器删除电影？', hint: '山野来信', rows: rows('源文件|家庭电影/山野来信.mkv'), actions: ['取消', '删除电影'] },
    { title: '删除《山野来信》的源文件？', hint: '会从媒体服务器移除影片文件。', rows: rows('受影响的文件|家庭电影/山野来信.mkv'), actions: ['保留影片', '删除源文件'] },
    '与移出片单区分。共享文件、分段文件或无法确认影响范围时，保留现有影响说明和再次确认动作。');
  group = '音乐';
  const songs = rows('山间邮路|林青 · 03:42', '回程|林青 · 04:08', '第一封信|林青 · 03:18', '天亮以前|林青 · 04:12');
  page('music-artist', '歌手与唱片目录', 'screens/music/artist_detail_screen.dart', 'detail',
    { title: '林青', hero: '林青', hint: '音乐人', rows: rows('山间回声|专辑 · 2025', '风来过|单曲 · 2024'), sections: ['专辑', '单曲'], actions: ['播放', '随机播放'] },
    { title: '音乐人', hero: '林青', hint: '华语民谣 · 歌手', rows: rows('山间回声|2025 · 专辑', '风来过|2024 · 单曲'), sections: ['专辑', '单曲与 EP'], actions: ['播放作品', '随机播放'] },
    '以唱片类型整理作品列表，简介与作品导航同屏。需要具有音乐资料的片库。');
  page('music-album', '专辑与曲目', 'screens/music/album_detail_screen.dart', 'music',
    { title: '山间回声', hero: '山间回声', hint: '林青 · 2025', rows: songs, actions: ['播放', '随机播放', '更多'] },
    { title: '山间回声', hero: '山间回声', hint: '林青 · 2025 · 4 首', rows: songs, actions: ['播放整张专辑', '随机播放'] },
    '保留多碟分组和歌曲顺序，曲目末端统一显示时长，歌手名仍可进入歌手页。');
  page('music-now', '音乐播放页', 'screens/music/now_playing_screen.dart', 'music',
    { title: '山间邮路', hero: '山间回声', hint: '林青 · 山间回声', rows: rows('进度|01:12 / 03:42'), actions: ['上一首', '暂停', '下一首', '歌词', '队列'] },
    { title: '山间邮路', hero: '山间回声', hint: '林青 · 专辑《山间回声》', rows: rows('播放进度|01:12 / 03:42'), actions: ['上一首', '暂停', '下一首', '看歌词', '播放列表'] },
    '竖屏让封面、进度和切歌操作上下排列；宽屏结合已有的侧边队列，电视保留远看可辨的播放焦点。');
  page('music-lyrics', '音乐 · 歌词', 'widgets/music/lyrics_view.dart', 'music',
    { title: '山间邮路', hint: '林青', rows: rows('穿过清晨的山谷|', '把来信投进晚风|当前歌词', '灯火停在远山中|'), actions: ['暂停', '返回封面'] },
    { title: '山间邮路', hint: '林青 · 歌词', rows: rows('穿过清晨的山谷|上一句', '把来信投进晚风|正在唱', '灯火停在远山中|下一句'), actions: ['暂停', '返回封面'] },
    '同步歌词突出当前行；普通文本歌词和无歌词状态仍按服务器实际返回呈现。');
  page('music-queue', '音乐 · 播放队列', 'screens/music/queue_sheet.dart', 'queue',
    { title: '队列', hint: '4 首', rows: songs, actions: ['打乱顺序', '清空队列'] },
    { title: '播放列表', hint: '4 首 · 顺序播放', rows: rows('山间邮路|正在播放 · 林青', '回程|下一首 · 林青', '第一封信|03:18', '天亮以前|04:12'), actions: ['随机排序', '清空列表'] },
    '用独立状态标识当前曲目，清空操作与播放、切换的主要操作分开。');
  page('music-timer', '音乐 · 定时停止', 'screens/music/now_playing_screen.dart', 'choice',
    { title: '睡眠定时器', rows: rows('15 分钟|', '30 分钟|', '60 分钟|', '本曲结束时|') },
    { title: '音乐何时停止', rows: rows('本曲播完|播完《山间邮路》', '15 分钟后|', '30 分钟后|', '60 分钟后|') },
    '在音乐播放页的更多菜单进入，将“播完本曲”与按时间停止区分。');
  group = '播放器';
  const videoSettings = 'widgets/video_controls/sheets/video_settings_sheet.dart';
  const prompts = 'screens/video_player/widgets/player_prompt_overlays.dart';
  const subtitleSearch = 'widgets/video_controls/sheets/subtitle_search_sheet.dart';
  const danmaku = 'widgets/video_controls/sheets/danmaku_sheet.dart';
  const queue = rows('第 2 集 · 站台|已看完', '第 3 集 · 迟来的信|正在播放', '第 4 集 · 雨停时|下一集');
  page('player', '视频播放器', 'screens/video_player_screen.dart', 'player',
    { title: '山野来信', hero: '山野来信', hint: '37:18 / 1:30:00', actions: ['暂停', '音轨与字幕', '章节', '设置'] },
    { title: '山野来信', hero: '山野来信', hint: '37:18 / 1:30:00', actions: ['暂停', '字幕', '倍速', '更多设置'] },
    '常用控制与进度条邻近，收起控制时沉浸播放。手机平板沿用横屏触控，电视以方向键唤起、移动焦点和返回。',
    all, { sources: ['lib/widgets/video_controls/mobile_video_controls.dart', 'lib/widgets/video_controls/desktop_video_controls.dart'],
      overrides: { phone: { before: { actions: ['锁屏', '暂停', '音轨与字幕', '设置'] } }, tablet: { before: { actions: ['锁屏', '暂停', '音轨与字幕', '设置'] } },
        tv: { after: { actions: ['暂停', '选集', '字幕', '更多设置'] } } } });
  page('player-tracks', '音轨与字幕', 'widgets/video_controls/sheets/track_sheet.dart', 'split',
    { title: '音轨与字幕', tabs: ['音轨', '字幕'], rows: rows('普通话 AAC|音轨 1 · 已选', '英语 AAC|音轨 2', '关闭|字幕', '简体中文 SRT|字幕 1'), actions: ['搜索字幕'] },
    { title: '声音和字幕', tabs: ['音轨', '字幕'], rows: rows('普通话|已选 · AAC · 音轨 1', '英语|AAC · 音轨 2', '简体中文|已选 · SRT', '关闭字幕|'), actions: ['查找更多字幕'] },
    '以语言作为选择的第一信息，让音轨、字幕及可选的第二字幕保持各自的当前选中态。');
  page('subtitle-search', '在线字幕搜索', subtitleSearch, 'search',
    { title: '搜索字幕', hint: '山野来信', tabs: ['全部', '迅雷', '射手'], rows: rows('山野来信 简体中文|迅雷 · SRT', '山野来信 双语|射手 · ASS'), actions: ['语言', '搜索'] },
    { title: '在线找字幕', hint: '山野来信', tabs: ['全部来源', '迅雷', '射手'], rows: rows('山野来信 · 简体中文|SRT · 迅雷', '山野来信 · 中英双语|ASS · 射手'), actions: ['语言筛选', '搜索'] },
    '让语言、文件格式和提供方可同时比较。有字幕服务、可下载候选时才显示实际来源。');
  page('subtitle-language', '字幕搜索 · 语言', subtitleSearch, 'choice',
    { title: '语言', hint: '搜索语言', rows: rows('Chinese|中文', 'English|英语', 'Japanese|日语') },
    { title: '要查找哪种语言', hint: '输入语言名称', rows: rows('中文|当前语言', '英语|English', '日语|日本語') },
    '选择语言后回到同一次字幕搜索，中文名称靠前，保留原文便于辨认。');
  page('player-quality', '版本与画质', 'widgets/video_controls/sheets/version_quality_sheet.dart', 'split',
    { title: '版本与画质', tabs: ['版本', '质量'], rows: rows('版本 1|4K · HEVC', '版本 2|1080p · H.264', '原始画质|已选', '1080p|8 Mbps') },
    { title: '选择播放画质', tabs: ['文件版本', '播放画质'], rows: rows('4K 版本|当前文件 · HEVC', '1080P 版本|H.264', '原画|当前画质', '1080P|8 Mbps') },
    '将选择文件与选择播放码率分开；仅有一个维度可选时使用单列。');
  page('player-chapters', '章节导航', 'widgets/video_controls/sheets/chapter_sheet.dart', 'queue',
    { title: '章节', rows: rows('片头|00:00', '上山|08:20', '山间邮局|29:14', '归家|56:08') },
    { title: '跳转章节', hint: '山野来信', rows: rows('01　片头|00:00', '02　上山|08:20', '03　山间邮局|29:14 · 当前章节', '04　归家|56:08') },
    '每个章节保留准确起始时间。手机、平板和方向键模式的电视用横向内容条呈现，鼠标模式可打开章节面板。',
    all, { sources: ['lib/widgets/video_controls/widgets/content_strip.dart'], overrides: { phone: { before: { tabs: ['章节', '队列'] } }, tablet: { before: { tabs: ['章节', '队列'] } }, tv: { before: { tabs: ['章节', '队列'] } } } });
  page('player-queue', '选集与视频队列', 'widgets/video_controls/sheets/queue_sheet.dart', 'queue',
    { title: '队列', rows: queue }, { title: '播放队列', hint: '春日列车 · 第 1 季', rows: queue, actions: ['返回播放'] },
    '在当前条目标出“正在播放”。有队列时触控端上滑、电视方向键进入内容条，桌面可直接打开队列列表。',
    all, { sources: ['lib/widgets/video_controls/widgets/content_strip.dart'], overrides: { phone: { before: { tabs: ['章节', '队列'] } }, tablet: { before: { tabs: ['章节', '队列'] } }, tv: { before: { tabs: ['章节', '队列'] } } } });
  page('player-settings', '播放中的设置', videoSettings, 'settings',
    { title: '设置', rows: rows('播放速度|1.0×', '缩放|100%', '版本与画质|原始', '睡眠定时器|关', '音频同步|0 ms', '字幕同步|0 ms') },
    { title: '播放设置', sections: ['观看', '声音与字幕'], rows: rows('播放速度|正常 · 1.0×', '画面缩放|100%', '播放画质|原画', '定时停止|关闭', '音频与字幕同步|均未调整') },
    '把设备和播放器支持的高级选项收在常用设置之后，同时保留当前值，避免误以为修改了全局偏好。');
  page('player-speed', '播放倍速', videoSettings, 'choice',
    { title: '播放速度', rows: rows('0.75×|', '1.0×|正常', '1.25×|', '1.5×|', '2.0×|') },
    { title: '倍速播放', rows: rows('0.75×|慢速', '1.0×|正常 · 正在使用', '1.25×|', '1.5×|', '2.0×|'), hint: '点播内容可更改播放速度' },
    '首屏展示常用档位，保留完整速度列表。直播不提供点播倍速入口。');
  page('player-zoom', '画面缩放', videoSettings, 'choice',
    { title: '缩放', rows: rows('重置|', '90%|', '100%|已选', '110%|', '120%|') },
    { title: '调整画面大小', rows: rows('100%|原始比例 · 当前', '90%|缩小画面', '110%|略微放大', '120%|放大画面'), actions: ['恢复原始比例'] },
    '把恢复原比例的动作放在同一面板，保留支持的缩放预设。');
  page('player-sleep', '视频定时停止', 'widgets/video_controls/widgets/sleep_timer_content.dart', 'choice',
    { title: '睡眠定时器', tabs: ['停止于', '时长'], rows: rows('本视频结束时|', '15 分钟|', '30 分钟|', '45 分钟|', '60 分钟|') },
    { title: '何时停止播放', rows: rows('本集结束|本集片尾时停止', '15 分钟后|', '30 分钟后|', '45 分钟后|', '60 分钟后|') },
    '把“本集结束”和按时长停止分开，倒计时生效时显示剩余时间。');
  page('player-sync', '音画与字幕同步', videoSettings, 'overlay',
    { title: '字幕同步', hint: '0 ms', rows: rows('字幕偏移|− / +'), actions: ['减小', '重置', '增加'] },
    { title: '校准字幕时间', hint: '0 毫秒', rows: rows('字幕时间|与画面同步'), actions: ['提前', '恢复同步', '延后'] },
    '以字幕或音频提前、延后的操作表达正负偏移，同一紧凑控制条可用于校准音轨。');
  page('player-skip', '每部作品的片头片尾', 'widgets/work_skip_settings_dialog.dart', 'form',
    { title: '跳过片头片尾', hint: '春日列车', fields: rows('片头开始|00:00', '片头结束|01:20', '片尾长度|01:40', '片尾恢复提前量|00:10'), actions: ['取消', '保存'] },
    { title: '设置《春日列车》的片头片尾', hint: '作用于整部剧集', fields: rows('片头开始时间|00:00', '片头结束时间|01:20', '距结尾多长算片尾|01:40', '片尾前恢复时长|00:10'), actions: ['保存设置'] },
    '先展示规则适用的影片或整部剧，再设置片头区间和片尾时长。仅支持按作品识别的媒体提供此入口。');
  page('player-skip-prompt', '播放提示 · 跳过片头片尾', 'widgets/video_controls/widgets/skip_marker_button.dart', 'overlay',
    { title: '春日列车', hint: '片头 · 00:16', actions: ['跳过片头'] },
    { title: '春日列车 · 第 3 集', hint: '片头时段', actions: ['跳过片头'] },
    '有章节标记或作品规则时，在画面边缘给出短时操作；片尾使用同位置的跳过提示。');
  page('player-next', '播放提示 · 即将播放下一集', prompts, 'overlay',
    { title: '下一集', hint: '春日列车 · S01E04 · 雨停时', actions: ['取消', '播放下一集'] },
    { title: '接下来播放第 4 集', hint: '春日列车 · 雨停时', rows: rows('即将自动播放|倒计时 5 秒'), actions: ['立即播放', '取消连播'] },
    '倒计时明确指向下一集的标题，保持取消连播随时可达。');
  page('player-still', '播放提示 · 是否继续观看', prompts, 'overlay',
    { title: '还在观看吗？', hint: '即将暂停播放', actions: ['暂停', '继续观看'] },
    { title: '要继续看《春日列车》吗？', hint: '即将自动暂停，进度会保留', actions: ['继续观看', '现在暂停'] },
    '连续播放到触发条件时，以当前剧名和自动暂停结果说明选择的影响。');
  page('player-locked', '触控锁屏', 'widgets/video_controls/widgets/screen_lock_overlay.dart', 'overlay',
    { title: '山野来信', hint: '已锁定 · 点击解锁', actions: ['解锁'] },
    { title: '屏幕已锁定', hint: '轻点锁形图标，再点一次解锁', actions: ['解锁屏幕'] },
    '维持两步解除触控锁定，避免握持手机或平板时误触进度。', touch);
  page('player-unavailable', '文件不可读 · 选择备用版本', 'screens/video_player/parts/errors.dart', 'choice',
    { title: '无法读取媒体', hint: '请选择其他版本', rows: rows('版本 2|1080p · H.264'), actions: ['取消'] },
    { title: '当前文件无法播放', hint: '《山野来信》还有 1 个可用版本', rows: rows('1080P 版本|H.264 · 备用来源'), actions: ['使用此版本', '返回影片'] },
    '仅在本地挂载文件读取失败且查到其他版本时提供切换。没有备用文件时沿用对应的错误提示。');
  page('player-danmaku', '弹幕 · 显示', danmaku, 'settings',
    { title: '弹幕', tabs: ['显示', '过滤', '来源'], rows: rows('启用弹幕|开', '自动匹配|开', '字号|24', '不透明度|80%', '滚动速度|正常', '显示区域|半屏') },
    { title: '弹幕显示', tabs: ['显示', '屏蔽', '来源'], rows: rows('显示弹幕|已开启', '画面占用|上半屏', '字体大小|24', '不透明度|80%', '滚动速度|正常', '自动匹配|开启') },
    '显示区域先于描边等细节设置，降低弹幕遮挡主要画面的概率。');
  page('player-danmaku-filter', '弹幕 · 屏蔽', danmaku, 'settings',
    { title: '弹幕', tabs: ['显示', '过滤', '来源'], rows: rows('屏蔽滚动弹幕|关', '屏蔽顶部弹幕|关', '屏蔽底部弹幕|关', '屏蔽彩色弹幕|关'), fields: rows('关键词|输入关键词'), actions: ['添加'] },
    { title: '弹幕屏蔽', tabs: ['显示', '屏蔽', '来源'], rows: rows('滚动弹幕|允许', '顶部弹幕|允许', '底部弹幕|允许', '彩色弹幕|允许'), fields: rows('屏蔽词|输入要隐藏的内容'), actions: ['添加屏蔽词'] },
    '将规则类型和用户自定义屏蔽词分开显示，使“屏蔽”开关的实际含义清楚。');
  page('player-danmaku-source', '弹幕 · 匹配来源', danmaku, 'search',
    { title: '弹幕来源', tabs: ['显示', '过滤', '来源'], hint: '搜索作品', rows: rows('春日列车|已匹配 · 第 3 集', '春日列车|第一季 · 8 集'), actions: ['重新匹配', '搜索'] },
    { title: '匹配弹幕', hint: '春日列车', tabs: ['显示', '屏蔽', '来源'], rows: rows('正在使用|春日列车 · 第 3 集', '春日列车（第 1 季）|选择对应分集'), actions: ['重新匹配'] },
    '先说明正在使用的作品和分集，再搜索替换来源。未配置可访问端点时显示弹幕服务状态。');
  page('player-audio-output', '播放中的音频输出设备', videoSettings, 'choice',
    { title: '音频输出', rows: rows('自动|已选', '扬声器|内置音频', 'HDMI|外接音频') },
    { title: '选择声音输出设备', rows: rows('跟随系统|当前', '内置扬声器|本机音频', 'HDMI|外接显示设备') },
    '宽屏桌面和电视布局可进入设备选择。列表由播放器枚举实际可用的音频设备。', ['desktop','tv']);
  page('player-channels', '播放中的声道上限', videoSettings, 'choice',
    { title: '声道限制', rows: rows('原始|已选', '5.1 声道|', '立体声|') },
    { title: '声音输出声道', rows: rows('保留原声道|当前', '最多 5.1 声道|适合多声道音响', '立体声|适合双声道设备') },
    '解释每个声道数与设备的关系。ExoPlayer 仅提供其支持的声道混合选项。');
  page('player-shaders', '画面着色器', videoSettings, 'choice',
    { title: '着色器', rows: rows('关闭|当前', 'NVScaler|', 'Anime4K Fast A|'), actions: ['导入着色器'] },
    { title: '画面增强', rows: rows('原始画面|未使用着色器', 'NVScaler|图像缩放', 'Anime4K Fast A|动画画面增强'), actions: ['导入着色器'] },
    '保留预设的技术名称，并说明用途。仅在支持着色器的 mpv 播放后端出现。');
  page('player-hdr', 'Linux · HDR 色调映射', videoSettings, 'choice',
    { title: 'HDR 色调映射', rows: rows('合成器|当前', '播放器|') },
    { title: '谁来处理 HDR 色调', rows: rows('系统合成器|由桌面显示环境处理', '播放器|由播放器处理') },
    '仅当 Linux 视频输出通道报告支持 HDR 时提供这个二级页面。', ['desktop']);
  page('player-performance', '播放性能统计', 'widgets/video_controls/widgets/performance_overlay/performance_overlay.dart', 'log',
    { title: '性能信息', rows: rows('视频|HEVC · 3840 × 2160', '音频|AAC · 48 kHz', '帧率|23.98 fps', '掉帧|0', '缓冲|18 秒', '播放器|mpv') },
    { title: '播放诊断', rows: rows('播放状态|直接播放 · mpv', '画面|4K HEVC · 23.98 fps', '流畅度|丢帧 0 · 缓冲 18 秒', '音频|AAC · 48 kHz'), sections: ['视频与音频', '缓冲与性能'] },
    '把卡顿排查最常用的帧率、掉帧和缓冲放在一起，保留后端可提供的技术指标。');
  page('player-mac-pip', 'macOS · 画中画占位', prompts, 'overlay',
    { title: '画中画已开启', hint: '视频正在画中画窗口播放' },
    { title: '正在小窗播放', hint: '山野来信 · 通过画中画窗口继续观看' },
    'macOS 将画面交给原生画中画窗口时，主窗口给出播放位置和状态。', ['desktop']);
  window.atlasPages.push(...items);
})();
