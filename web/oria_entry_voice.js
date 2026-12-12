(() => {
  const Recognition = window.SpeechRecognition || window.webkitSpeechRecognition;
  let cancel = null;

  window.oriaEntryVoiceAvailable = () => Boolean(Recognition && window.isSecureContext);
  window.oriaCancelEntryListening = () => cancel?.();
  window.oriaListenForEntry = () => new Promise((resolve) => {
    if (!window.oriaEntryVoiceAvailable()) return resolve('');
    cancel?.();
    const recognition = new Recognition();
    recognition.lang = 'pt-BR';
    recognition.continuous = false;
    recognition.interimResults = false;
    let finished = false;
    const finish = (text) => {
      if (finished) return;
      finished = true;
      clearTimeout(timer);
      cancel = null;
      resolve(text);
    };
    cancel = () => {
      finish('');
      try { recognition.abort(); } catch (_) { /* Already stopped. */ }
    };
    const timer = setTimeout(cancel, 15000);
    recognition.onresult = (event) => {
      finish(event.results[event.resultIndex]?.[0]?.transcript || '');
    };
    recognition.onerror = () => finish('');
    recognition.onend = () => finish('');
    try { recognition.start(); } catch (_) { finish(''); }
  });
})();
