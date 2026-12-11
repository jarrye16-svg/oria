// Mantém a cor da barra do navegador / barra de status do iPhone igual ao
// fundo do Oria. Chamado pelo app (lib/core/browser_chrome_web.dart) sempre
// que o tema muda.
(function () {
  function setChrome(color) {
    var metas = document.querySelectorAll('meta[name="theme-color"]');
    for (var i = 0; i < metas.length; i++) {
      metas[i].setAttribute('content', color);
      metas[i].removeAttribute('media');
    }
    document.documentElement.style.backgroundColor = color;
    if (document.body) document.body.style.backgroundColor = color;
  }
  window.oriaSetChrome = setChrome;

  // Remove o aviso "Carregando o Oria…" do index.html quando o app desenha
  // a primeira tela.
  window.oriaHideLoading = function () {
    var el = document.getElementById('oria-loading');
    if (el && el.parentNode) el.parentNode.removeChild(el);
  };
})();
