{{flutter_js}}
{{flutter_build_config}}

if ('serviceWorker' in navigator) {
  window.addEventListener('load', function () {
    navigator.serviceWorker
      .register('sw.js', { updateViaCache: 'none' })
      .catch(function (err) {
        console.warn('Service worker registration failed:', err);
      });
  });
}

_flutter.loader.load({
  onEntrypointLoaded: async function (engineInitializer) {
    const config = {};
    if (window.__bassdriveStandaloneHost) {
      config.hostElement = window.__bassdriveStandaloneHost;
    }
    const appRunner = await engineInitializer.initializeEngine(config);
    await appRunner.runApp();
  },
});
