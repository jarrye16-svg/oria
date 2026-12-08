// Aplica a cor do tema salvo antes do Flutter carregar, para a barra de
// status e o fundo já abrirem na cor certa (claro ou escuro).
(function () {
  try {
    var raw = localStorage.getItem('flutter.oria.theme_mode') || '';
    var mode = raw.replace(/"/g, '');
    var dark = mode === 'dark' ||
      (mode === 'system' && window.matchMedia &&
        window.matchMedia('(prefers-color-scheme: dark)').matches);
    var color = dark ? '#0B1220' : '#F4F7FC';
    var meta = document.querySelector('meta[name="theme-color"]');
    if (meta) meta.setAttribute('content', color);
    document.documentElement.style.backgroundColor = color;
  } catch (e) {}
})();
