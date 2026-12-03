(() => {
  const group='启动与系统';
  const devices=['phone','tablet','desktop','tv'];
  function page(id,title,source,kind,before,after,notes,targets=devices){
    return {id,title,group,source,kind,before,after,notes,devices:targets};
  }
  window.atlasPages.push(
    {...page('remote-host-session','遥控接收会话','lib/widgets/companion_remote/remote_session_dialog.dart','overlay',
      {title:'遥控会话',rows:[['接收服务','正在运行'],['连接的设备','客厅平板']],actions:['停止服务','最小化']},
      {title:'本机正在接收遥控',rows:[['当前连接','客厅平板'],['服务状态','在后台保持连接']],actions:['在后台运行','停止接收']},
      '当前代码保留此会话对话框，未发现主导航入口。把收起面板和停止服务分别命名，保留启动失败后的重试。'),group:'遥控会话 · 保留实现'},
    {...page('lan-pair','局域网配对确认','lib/widgets/lan_pair_prompt_host.dart','overlay',
      {title:'设备请求配对',hint:'客厅电视希望与此设备配对。',rows:[['配对码','3821']],actions:['取消','确认配对']},
      {title:'与客厅电视配对？',hint:'请核对两台设备上的配对码。',rows:[['两端校验码','3821'],['设备类型','Android TV']],actions:['确认配对','取消']},
      '把设备名称和两端校验码放在同一视线内。发现设备和收到请求共用一套核对方式。'),group:'跨设备遥控'},
    {...page('lan-wait','等待对端确认','lib/widgets/lan_pair_prompt_host.dart','overlay',
      {title:'设备配对',hint:'等待客厅电视确认。',rows:[['配对码','3821']],actions:['取消']},
      {title:'请在客厅电视上确认',hint:'在电视上核对配对码并选择确认。',rows:[['配对码','3821'],['连接状态','等待对方确认']],actions:['取消等待']},
      '发出请求后把确认动作指向另一台设备，同时保留取消和超时状态。'),group:'跨设备遥控'},
    {...page('music-mini','全局迷你播放器','lib/widgets/music/mini_player.dart','mini',
      {title:'媒体库',hero:'山间邮路',hint:'林青 · 山间回声',actions:['暂停','下一首']},
      {title:'媒体库',hero:'山间邮路',hint:'林青 · 山间回声',actions:['暂停','下一首']},
      '封面、曲名和播放控制放在一行。手机播放器贴在底部导航上方，桌面固定在右下角，点开封面进入完整播放页。',['phone','tablet','desktop']),group:'音乐'},
    page('startup','启动与连接','lib/main.dart','startup',
      {title:'TTPlay',hint:'正在连接服务器',rows:[['家庭媒体库','已连接'],['客厅收藏','连接中']]},
      {title:'正在打开媒体库',hint:'TTPlay',rows:[['家庭媒体库','已连接'],['客厅收藏','连接中']]},
      '启动画面保留应用标志，逐行显示服务器连接结果。窄屏让状态文字换行，宽屏把结果收拢到中央。'),
    page('startup-failure','启动失败与诊断','lib/widgets/startup_failure_view.dart','log',
      {title:'启动失败',hint:'初始化应用设置时出现错误',rows:[['详细信息','初始化阶段 · 本机偏好设置']],actions:['重试','查看详细信息','修复']},
      {title:'暂时无法打开 TTPlay',hint:'读取本机设置时出现问题，可以先重试。',rows:[['发生位置','应用启动 / 读取设置'],['诊断信息','展开错误详情、复制或上传诊断']],actions:['重新启动加载','查看诊断','修复设置']},
      '把可恢复动作放在错误标题下方，技术细节默认折叠。只有故障类型支持修复时才显示修复入口。'),
    page('startup-repair','修复本机设置','lib/main.dart','overlay',
      {title:'修复本地数据',hint:'将尝试修复无法读取的设置。',actions:['取消','修复']},
      {title:'修复本机设置？',rows:[['修复对象','无法读取的本机偏好'],['登录状态','若无法恢复密钥，需要重新登录']],actions:['返回','确认修复']},
      '按本次修复能挽回的凭据显示实际影响，确认前分别交代账号、配置与媒体数据。'),
    page('startup-outcome','修复结果与重启','lib/main.dart','overlay',
      {title:'修复已完成',rows:[['登录信息','已保留'],['备份位置','本机备份文件']],actions:['关闭','删除备份']},
      {title:'本机设置已恢复',rows:[['账号状态','本次修复已保留登录信息'],['备份文件','查看本机文件位置']],actions:['完成','管理备份']},
      '修复结果说明哪些会话保留、哪些需要重新登录。必须重启时，后续步骤改为重启，清理备份保留独立确认。'),
    page('deep-item','分享影片链接','lib/widgets/deep_link_dialog.dart','qr',
      {title:'链接',hint:'使用 TTPlay 打开此作品',rows:[['以此档案打开','关闭']],actions:['复制','关闭']},
      {title:'分享《山野来信》',hint:'用手机扫描，可在 TTPlay 中打开影片。',rows:[['打开时使用','当前观看者的档案']],actions:['复制影片链接','完成']},
      '用片名标识二维码的目标，把档案选项与分享操作分开。tvOS 没有剪贴板，保留扫码。'),
    page('deep-profile','分享档案链接','lib/widgets/deep_link_dialog.dart','qr',
      {title:'链接',hint:'使用此链接打开个人档案。',actions:['复制','关闭']},
      {title:'打开「家庭」档案',hint:'扫码后由 TTPlay 切换到这个档案。',actions:['复制档案链接','完成']},
      '标题直接指明目标档案，复制按钮说明链接用途。tvOS 以二维码交接。'),
    page('update','版本更新','lib/utils/update_dialog.dart','overlay',
      {title:'有可用更新',hint:'发现新版本',rows:[['版本说明','播放与稳定性改进']],actions:['稍后','跳过此版本','查看更新']},
      {title:'TTPlay 有新版本',rows:[['本次更新','播放与稳定性改进'],['当前进度','等待开始']],actions:['查看更新','稍后再说','跳过版本']},
      '按安装渠道展示发布页或下载安装。Android 安装包下载时保留进度、取消和失败重试，已准备的桌面更新提供重启应用。'),
    page('tv-keyboard','遥控器屏幕键盘','lib/widgets/tv_virtual_keyboard.dart','keyboard',
      {title:'输入文字',hint:'搜索',rows:[['键盘','字母与符号']],actions:['Space','清空','完成']},
      {title:'搜索媒体库',hint:'输入片名或关键字',rows:[['键盘','字母与符号']],actions:['空格','清空','搜索']},
      '按键与当前输入内容同屏，方向键移动焦点，确认键输入。数字字段显示数字键盘。',['tv'])
  );
  const hosts={home:'lib/screens/main_screen.dart','library-browse':'lib/screens/libraries/libraries_screen.dart','live-guide':'lib/screens/livetv/live_tv_screen.dart','collection-detail':'lib/screens/base_media_list_detail_screen.dart'};
  for(const p of window.atlasPages)if(hosts[p.id])p.sources=[...new Set([...(p.sources||[]),hosts[p.id]])];
})();
