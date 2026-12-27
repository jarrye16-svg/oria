// Aviso de cookies e armazenamento. O app só usa o que é essencial, então o
// aviso informa e não pede permissão. Se um dia entrar analytics ou pixel, ele
// precisa ser bloqueado até a pessoa aceitar, com opção de recusar.
(function () {
  var key = 'oria.storageNotice.v1';
  try {
    if (localStorage.getItem(key)) return;
  } catch (_) {}

  var style = document.createElement('style');
  style.textContent =
    '#oria-notice{position:fixed;z-index:2147483000;left:12px;right:12px;' +
    'bottom:calc(12px + env(safe-area-inset-bottom));max-width:640px;margin:0 auto;' +
    'display:flex;gap:14px;align-items:center;padding:14px 16px;border-radius:16px;' +
    'background:#0F172A;color:#E8EDF6;box-shadow:0 10px 30px rgba(15,23,42,.35);' +
    'font:500 13px/1.45 Roboto,-apple-system,"Segoe UI",sans-serif}' +
    '#oria-notice p{margin:0;flex:1}#oria-notice a{color:#A9BEFF}' +
    '#oria-notice button{border:0;border-radius:12px;min-height:44px;padding:0 16px;' +
    'background:#2453D4;color:#fff;font:700 13px Roboto,-apple-system,"Segoe UI",sans-serif;cursor:pointer}' +
    '#oria-notice a:focus-visible,#oria-notice button:focus-visible{outline:3px solid #A9BEFF;outline-offset:2px}';
  document.head.appendChild(style);

  var box = document.createElement('div');
  box.id = 'oria-notice';
  box.setAttribute('role', 'region');
  box.setAttribute('aria-label', 'Aviso de cookies');
  var text = document.createElement('p');
  text.append('Guardamos no seu aparelho só o essencial para o login e suas preferências. Sem anúncios nem rastreadores. ');
  var link = document.createElement('a');
  link.href = new URL('termos.html#cookies', document.baseURI).href;
  link.target = '_blank';
  link.rel = 'noopener';
  link.textContent = 'Saiba mais';
  text.append(link);
  var button = document.createElement('button');
  button.type = 'button';
  button.textContent = 'Entendi';
  button.addEventListener('click', function () {
    try {
      localStorage.setItem(key, new Date().toISOString());
    } catch (_) {}
    box.remove();
  });
  box.append(text, button);
  document.body.appendChild(box);
})();
