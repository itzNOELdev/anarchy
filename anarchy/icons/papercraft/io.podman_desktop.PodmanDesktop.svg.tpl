<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Podman Desktop</title>
  <desc>A container in paper inside a hexagon in the main color, on a dark tile.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="62" y="58" width="388" height="388" rx="88" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="62" y="58" width="388" height="388" rx="88" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="3"/>
  <path d="M256 92L394 172V332L256 412L118 332V172ZM256 130L150 191V313L256 374L362 313V191Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <path d="M256 92L394 172V332L256 412L118 332V172ZM256 130L150 191V313L256 374L362 313V191Z" fill-rule="evenodd" fill="url(#main)"/>
  <rect x="168" y="208" width="176" height="88" rx="10" fill="{{ icon_shadow }}" transform="translate(0 7)"/>
  <rect x="168" y="208" width="176" height="88" rx="10" fill="{{ icon_paper }}"/>
  <path d="M190 226H206V278H190ZM222 226H238V278H222ZM254 226H270V278H254ZM286 226H302V278H286ZM318 226H330V278H318Z" fill-rule="evenodd" fill="{{ icon_ink }}"/>
  <path d="M118 172L256 92V130L150 191Z" fill-rule="evenodd" fill="{{ icon_mark }}"/>
</svg>
