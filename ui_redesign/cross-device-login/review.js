const screen = document.querySelector("#screen");
const phone = document.querySelector("#phone");
const views = ["tv", "pc", "web", "admin"];
let view = views.includes(location.hash.slice(1))
  ? location.hash.slice(1)
  : "tv";
let method, state, expires;
let loginOpen = false;
let accountMenuOpen = false;
let shelfScroll = 0;
const previewSession = {};
function remembered(device) {
  try {
    return (
      localStorage.getItem("dsplay-review-v2-" + device) ||
      previewSession[device]
    );
  } catch {
    return previewSession[device];
  }
}
function remember(value) {
  previewSession[view] = value;
  try {
    if (value) localStorage.setItem("dsplay-review-v2-" + view, value);
    else localStorage.removeItem("dsplay-review-v2-" + view);
  } catch {
    /* Some browsers disable storage for local HTML files. */
  }
}
function deviceView() {
  return view === "tv" || view === "pc";
}
function onLibrary() {
  return deviceView() && !loginOpen;
}
const name = {
  tv: "客厅电视",
  pc: "书房电脑",
  web: "网页用户中心",
  admin: "平台管理员后台",
};
const platform = {
  tv: "Android TV",
  pc: "Windows 11 · DSplay",
  web: "Edge · Windows 11",
};
const paths = {
  user: '<circle cx="12" cy="8" r="3.5"/><path d="M4 21v-2a8 8 0 0 1 16 0v2"/>',
  tv: '<rect x="2" y="4" width="20" height="14" rx="2"/><path d="M8 21h8"/>',
  pc: '<rect x="3" y="3" width="18" height="13" rx="2"/><path d="M9 20h6m-3-4v4"/>',
  web: '<circle cx="12" cy="12" r="9"/><ellipse cx="12" cy="12" rx="4" ry="9"/><path d="M3 12h18"/>',
  shield:
    '<path d="m12 2 8 3v6c0 5-4 8-8 11-4-3-8-6-8-11V5z"/><path d="m8 12 3 3 5-6"/>',
  key: '<circle cx="8" cy="9" r="4"/><path d="m11 12 8 8h3v-3h-3v-3h-3"/>',
  ok: '<circle cx="12" cy="12" r="9"/><path d="m7 12 3 3 7-7"/>',
  clock: '<circle cx="12" cy="12" r="9"/><path d="M12 6v6l4 2"/>',
  lock: '<rect x="5" y="10" width="14" height="11" rx="2"/><path d="M8 10V7a4 4 0 0 1 8 0v3"/>',
};
function ic(key) {
  return (
    '<svg class="ic" viewBox="0 0 24 24" aria-hidden="true">' +
    paths[key] +
    "</svg>"
  );
}
function brand(small = false) {
  return (
    '<div class="brand ' +
    (small ? "mini" : "") +
    '"><img src="../../assets/dsplay_icon.png" alt="">DSplay</div>'
  );
}
function reset() {
  loginOpen = view === "tv" ? !remembered(view) : view !== "pc";
  accountMenuOpen = false;
  shelfScroll = 0;
  method =
    view === "admin" ||
    (view === "web" && matchMedia("(max-width: 600px)").matches)
      ? "password"
      : "qr";
  state = "waiting";
  expires = Date.now() + 5 * 60 * 1000;
}
function setView(next) {
  view = next;
  history.replaceState(null, "", "#" + view);
  reset();
  render();
}
function choice() {
  return (
    '<div class="choice" aria-label="登录方式">' +
    [
      ["qr", "扫码登录"],
      ["password", "密码登录"],
    ]
      .map(
        ([id, label]) =>
          '<button data-action="' +
          id +
          '" aria-pressed="' +
          (id === method) +
          '" class="' +
          (id === method ? "selected" : "") +
          '">' +
          label +
          "</button>",
      )
      .join("") +
    "</div>"
  );
}
function timerText() {
  const n = Math.max(0, Math.ceil((expires - Date.now()) / 1000));
  return Math.floor(n / 60) + ":" + String(n % 60).padStart(2, "0");
}
function code() {
  const overlays = {
    expired:
      ic("clock") +
      '<span>二维码已过期</span><button data-action="refresh">刷新二维码</button>',
    scanned: ic("ok") + "<span>已扫码</span>",
    cancelled:
      ic("shield") +
      '<span>已取消授权</span><button data-action="refresh">重新出码</button>',
  };
  const cover = overlays[state];
  const status =
    state === "waiting"
      ? '二维码有效期 <b class="timer">' + timerText() + "</b>"
      : state === "scanned"
        ? "请在手机上确认登录"
        : state === "expired"
          ? "刷新后可重新扫描"
          : "可重新扫码或使用密码登录";
  return (
    '<div class="qr ' +
    (cover ? "cover" : "") +
    '"><img alt="审查用示例二维码" src="demo-qr.png">' +
    (cover ? '<div class="qr-cover">' + cover + "</div>" : "") +
    '</div><div class="status"><i></i>' +
    status +
    "</div>"
  );
}
function help() {
  return '<p class="qr-help">打开手机 DSplay，点右上角头像<br>选择 <strong>「扫一扫登录」</strong></p>';
}
function fields() {
  const isAdmin = view === "admin";
  const isRegister = method === "register";
  return (
    '<form class="fields"><label>' +
    (isAdmin ? "管理员账号" : view === "web" ? "用户名 / 邮箱" : "用户名") +
    '<input autocomplete="off" placeholder="' +
    (isAdmin ? "输入管理员用户名" : "输入账号") +
    '" required></label><label>密码<input type="password" autocomplete="off" placeholder="输入密码" required></label>' +
    (isRegister
      ? '<label>确认密码<input type="password" autocomplete="off" placeholder="再次输入密码" required></label>'
      : "") +
    '<button class="primary" type="submit">' +
    (isAdmin ? "登录管理后台" : isRegister ? "注册并登录" : "登录") +
    "</button></form>" +
    (view === "pc" || view === "tv"
      ? '<button class="link" data-action="' +
        (isRegister ? "password" : "register") +
        '">' +
        (isRegister ? "返回密码登录" : "注册账号") +
        "</button>"
      : "")
  );
}
function done() {
  const dest = {
    tv: "正在进入电视媒体库",
    pc: "正在进入电脑媒体库",
    web: "正在进入用户中心",
    admin: "正在进入管理后台",
  };
  return (
    '<div class="done" role="status">' +
    ic("ok") +
    "<strong>登录成功</strong><p>" +
    dest[view] +
    "</p></div>"
  );
}
function tv() {
  if (!loginOpen) return library();
  const isQr = method === "qr";
  const instructions = isQr
    ? "打开手机 DSplay，点媒体库右上角头像，<br>选择「扫一扫登录」。"
    : "使用 DSplay 账号，<br>同步你的片库和观看进度。";
  return (
    '<section class="tv">' +
    brand() +
    '<div class="tv-grid"><div class="tv-copy"><div class="tag">' +
    ic("tv") +
    "客厅电视 · Android TV</div><h1>登录这台电视</h1><p>" +
    instructions +
    '</p></div><div class="tv-panel">' +
    (state === "done"
      ? done()
      : "<h2>" +
        (isQr
          ? "用手机扫码"
          : method === "register"
            ? "注册账号"
            : "密码登录") +
        "</h2>" +
        (isQr ? code() : fields()) +
        '<div><button class="focus-btn" data-action="' +
        (isQr ? "password" : "qr") +
        '">' +
        ic(isQr ? "key" : "tv") +
        (isQr ? "使用账号密码" : "返回扫码登录") +
        '</button></div><button class="tv-skip" data-action="skip">跳过登录，进入本机媒体库 <span aria-hidden="true">›</span></button>') +
    "</div></div></section>"
  );
}
const shows = [
  ["绝命律师", "2015", 1, 0],
  ["切尔诺贝利", "2019", 2, 0],
  ["葬送的芙莉莲", "2023", 1, 1],
  ["豪斯医生", "2004", 3, 1],
  ["消消气", "2000", 3, 0],
  ["死亡笔记", "2006", 4, 0],
  ["进击的巨人", "2013", 0, 0],
  ["奔腾年代", "2014", 2, 1],
  ["鬼灭之刃", "2019", 5, 0],
  ["嗜血法医", "2006", 6, 0],
  ["咒术回战", "2020", 5, 1],
  ["日常", "2011", 6, 1],
];
function library() {
  const signed = remembered(view) === "signed";
  const posters = shows
    .map(([title, year, col, row]) => {
      const x = ((63.5 + 104.9 * col) / (800 - 98)) * 100;
      const y = ((68 + 173.5 * row) / (500 - 147)) * 100;
      return `<article class="show"><div class="poster" style="background-position:${x}% ${y}%"></div><strong>${title}</strong><small>${year}</small></article>`;
    })
    .join("");
  const menu = !accountMenuOpen
    ? ""
    : `<div class="local-menu"><small>${signed ? "当前账号" : "本地模式"}</small>${signed ? "<strong>小林 · lin</strong>" : '<button data-action="open-login">登录并同步 <span aria-hidden="true">›</span></button>'}</div>`;
  const chrome =
    view === "pc"
      ? `<div class="windowbar">${brand(true)}<span class="window-orn" aria-hidden="true"><span>−</span><span>□</span><span>×</span></span></div>`
      : "";
  return `<section class="library" ${loginOpen ? "inert" : ""}>${chrome}<div class="library-frame">
    <aside class="library-rail">${brand()}<div class="side-items"><span>发现</span><b>媒体库</b><span>搜索</span><span>下载</span></div></aside>
    <div class="library-content"><header><div><small>${signed ? "我的媒体库" : "本机媒体库"}</small><h1>剧集</h1></div><div class="account-anchor">
    <button class="account-entry" data-action="account" aria-expanded="${accountMenuOpen}"><i>${signed ? "林" : ic("user")}</i>${signed ? "小林" : "本地模式"} <span aria-hidden="true">⌄</span></button>${menu}</div></header>
    <div class="shelf" tabindex="-1"><div class="shows">${posters}</div></div></div></div></section>`;
}
function pc() {
  const home = library();
  if (!loginOpen) return home;
  const qr = method === "qr";
  return (
    home +
    `<div class="modal-scrim"><section class="pc-dialog" role="dialog" aria-modal="true" aria-labelledby="pc-heading">
    <button class="close-login" data-action="close" aria-label="关闭登录弹窗">×</button>
    <h2 id="pc-heading">${qr ? "扫码登录 DSplay" : method === "register" ? "注册 DSplay" : "密码登录 DSplay"}</h2>
    ${qr ? code() + help() : fields()}
    <div class="change-method"><button class="link" data-action="${qr ? "password" : "qr"}">${qr ? "使用账号密码登录" : "使用手机扫码登录"}</button></div>
    </section></div>`
  );
}
function web() {
  const admin = view === "admin";
  return (
    '<section class="web"><header class="web-head">' +
    brand() +
    '<button class="site-link" data-action="' +
    (admin ? "web" : "admin") +
    '">' +
    (admin ? "返回用户登录" : "平台管理员入口") +
    ' ↗</button></header><div class="web-main"><div class="web-card">' +
    (state === "done"
      ? done()
      : admin
        ? '<div class="admin-glyph">' +
          ic("shield") +
          '</div><h2>平台管理员登录</h2><p class="desc">管理服务器和系统配置</p>' +
          fields()
        : '<h2>登录用户中心</h2><p class="desc">管理你的登录设备和账号安全</p>' +
          choice() +
          (method === "qr" ? code() + help() : fields())) +
    '</div></div><footer class="web-footer">' +
    ic("lock") +
    "play.io.github.fu5502" +
    (admin ? "/admin" : "/login") +
    "</footer></section>"
  );
}
function render() {
  document.querySelectorAll("[data-view]").forEach((b) => {
    b.classList.toggle("active", b.dataset.view === view);
    b.setAttribute("aria-pressed", String(b.dataset.view === view));
  });
  document
    .querySelectorAll("[data-sim]")
    .forEach(
      (b) =>
        (b.disabled =
          b.dataset.sim !== "reset" &&
          b.dataset.sim !== "reopen" &&
          (onLibrary() || method !== "qr" || state !== "waiting")),
    );
  document.querySelector("[data-sim=reopen]").hidden = !deviceView();
  screen.innerHTML = view === "tv" ? tv() : view === "pc" ? pc() : web();
  const shelf = screen.querySelector(".shelf");
  if (shelf) shelf.scrollTop = shelfScroll;
}
screen.addEventListener(
  "scroll",
  (e) => {
    if (e.target.matches(".shelf")) shelfScroll = e.target.scrollTop;
  },
  true,
);
function leaveLogin(signed = false) {
  if (signed) remember("signed");
  else if (view === "tv" && !remembered(view)) remember("local");
  loginOpen = false;
  accountMenuOpen = false;
  state = "idle";
}
function finishLogin() {
  if (deviceView()) leaveLogin(true);
  else state = "done";
}
function showPhone() {
  state = "scanned";
  render();
  const title = {
    tv: "登录这台电视？",
    pc: "登录这台电脑？",
    web: "登录网页用户中心？",
  }[view];
  phone.innerHTML =
    '<div class="phone-status"><b>9:41</b><span>▮▮▮</span></div><div class="phone-top"><b>扫一扫登录</b></div><div class="phone-sheet"><h2 id="phone-title">' +
    title +
    "</h2><dl><dt>设备</dt><dd>" +
    name[view] +
    "</dd><dt>平台</dt><dd>" +
    platform[view] +
    "</dd>" +
    (view === "web"
      ? "<dt>网站</dt><dd>play.io.github.fu5502</dd>"
      : "<dt>服务器</dt><dd>play.io.github.fu5502</dd>") +
    '<dt>登录账号</dt><dd>小林 · lin</dd></dl><button class="primary" data-action="approve">确认授权登录</button><button class="link" data-action="cancel">取消</button></div>';
  phone.showModal();
}
phone.addEventListener("cancel", () => {
  state = "cancelled";
  render();
});
document.addEventListener("click", (e) => {
  const b = e.target.closest("button");
  if (!b) return;
  if (b.dataset.view) {
    setView(b.dataset.view);
    return;
  }
  const a = b.dataset.action || b.dataset.sim;
  if (!a) return;
  if (a === "web" || a === "admin") {
    setView(a);
    return;
  }
  if (a === "scan") {
    showPhone();
    return;
  }
  if (a === "approve" || a === "cancel") {
    phone.close();
    if (a === "approve") finishLogin();
    else state = "cancelled";
  }
  if (a === "reset") {
    if (deviceView()) remember(null);
    reset();
  }
  if (a === "reopen") reset();
  if (a === "account") accountMenuOpen = !accountMenuOpen;
  if (a === "open-login") {
    if (remembered(view) === "signed") return;
    accountMenuOpen = false;
    loginOpen = true;
    method = "qr";
    state = "waiting";
    expires = Date.now() + 300000;
  }
  if (a === "close" || a === "skip") leaveLogin();
  if (a === "expire") state = "expired";
  if (["qr", "password", "register", "refresh"].includes(a)) {
    method = a === "refresh" ? "qr" : a;
    state = "waiting";
    expires = Date.now() + 300000;
  }
  render();
  if (a === "open-login" && view === "pc")
    screen.querySelector(".close-login")?.focus({ preventScroll: true });
  if (a === "close" || a === "skip" || a === "approve")
    screen.querySelector(".account-entry")?.focus({ preventScroll: true });
  if (view === "pc" && (a === "password" || a === "register"))
    screen.querySelector("input")?.focus({ preventScroll: true });
  if (view === "pc" && (a === "qr" || a === "refresh"))
    screen.querySelector(".close-login")?.focus({ preventScroll: true });
  if (view === "tv" && (a === "password" || a === "register"))
    screen.querySelector("input")?.focus();
  if (view === "tv" && (a === "qr" || a === "refresh"))
    screen.querySelector(".focus-btn")?.focus();
});
document.addEventListener("submit", (e) => {
  e.preventDefault();
  const inputs = e.target.querySelectorAll("input");
  if (method === "register" && inputs[1].value !== inputs[2].value) {
    inputs[2].setCustomValidity("两次密码不一致");
    inputs[2].reportValidity();
    inputs[2].setCustomValidity("");
    return;
  }
  finishLogin();
  render();
});
document.addEventListener("keydown", (e) => {
  if (phone.open) return;
  if (e.key === "Escape" && (accountMenuOpen || (deviceView() && loginOpen))) {
    e.preventDefault();
    if (accountMenuOpen) accountMenuOpen = false;
    else leaveLogin();
    render();
    screen.querySelector(".account-entry")?.focus();
    return;
  }
  const modal = screen.querySelector(".pc-dialog");
  if (modal && e.key === "Tab") {
    const buttons = [...modal.querySelectorAll("input,button:not(:disabled)")];
    const current = buttons.indexOf(document.activeElement);
    if (
      current < 0 ||
      (e.shiftKey && current === 0) ||
      (!e.shiftKey && current === buttons.length - 1)
    ) {
      e.preventDefault();
      buttons[e.shiftKey ? buttons.length - 1 : 0]?.focus();
    }
  }
  if (
    view !== "tv" ||
    phone.open ||
    !["ArrowDown", "ArrowUp", "ArrowLeft", "ArrowRight"].includes(e.key)
  )
    return;
  const targets = [...screen.querySelectorAll("button:not(:disabled),input")];
  if (!targets.length) return;
  const index = targets.indexOf(document.activeElement);
  const delta = ["ArrowUp", "ArrowLeft"].includes(e.key) ? -1 : 1;
  const next =
    index < 0 ? 0 : (index + delta + targets.length) % targets.length;
  e.preventDefault();
  targets[next].focus();
});
setInterval(() => {
  if (onLibrary() || !["waiting", "scanned"].includes(state) || method !== "qr")
    return;
  if (Date.now() >= expires) {
    if (phone.open) phone.close();
    state = "expired";
    render();
    return;
  }
  const t = screen.querySelector(".timer");
  if (t) t.textContent = timerText();
}, 1000);
reset();
render();
