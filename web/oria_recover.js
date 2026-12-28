// Se um script do app chegar errado (por exemplo, no minuto de uma publicação),
// busca a página e o arquivo de novo, sem cache, e recarrega. Uma vez por minuto.
(function () {
  var key = 'oria.recover.at';
  window.addEventListener('error', function (event) {
    var src = event.target && event.target.tagName === 'SCRIPT' && event.target.src;
    if (!src || !/\/(flutter_bootstrap|main\.dart)[^/]*\.js/.test(src)) return;
    if (new URL(src).origin !== location.origin) return;
    try {
      if (Date.now() - Number(sessionStorage.getItem(key) || 0) < 60000) return;
      sessionStorage.setItem(key, String(Date.now()));
    } catch (_) {
      return;
    }
    setTimeout(function () {
      fetch(src, { cache: 'reload' }).finally(function () { location.reload(); });
    }, 3000);
  }, true);
})();
