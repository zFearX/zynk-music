// ZYNK-GUARD: NÃO REMOVER/REFATORAR. Flag central de stream proxy.
// ZYNK-LOCK: default false = Rota A (WebView oficial). true = Rota B (stream backend).
const bool kEnableStreamProxy = bool.fromEnvironment(
  'ENABLE_STREAM_PROXY',
  defaultValue: false,
);