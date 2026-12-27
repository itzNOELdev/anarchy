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
  <path d="M256 92L394 172V332L256 412L118 332V172ZM256 132L152 192V312L256 372L360 312V192Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <path d="M256 92L394 172V332L256 412L118 332V172ZM256 132L152 192V312L256 372L360 312V192Z" fill-rule="evenodd" fill="url(#main)"/>
  <rect x="172" y="208" width="168" height="88" rx="12" fill="{{ icon_shadow }}" transform="translate(0 7)"/>
  <rect x="172" y="208" width="168" height="88" rx="12" fill="{{ icon_paper }}"/>
  <path d="M198 230H216V274H198ZM232 230H250V274H232ZM266 230H284V274H266ZM300 230H314V274H300Z" fill-rule="evenodd" fill="{{ icon_on_paper }}"/>
</svg>
