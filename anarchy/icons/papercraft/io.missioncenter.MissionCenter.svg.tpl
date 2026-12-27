<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Mission Center</title>
  <desc>A dashboard with a pulse in the main color beside a sidebar.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="54" y="82" width="404" height="336" rx="28" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="54" y="82" width="404" height="336" rx="28" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="3"/>
  <rect x="84" y="112" width="82" height="276" rx="16" fill="{{ icon_ink }}"/>
  <path d="M106 160H144M106 206H144M106 252H144" fill="none" stroke="{{ icon_mark }}" stroke-width="14" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M200 240H252L284 156L330 316L360 240H420" fill="none" stroke="{{ icon_shadow }}" stroke-width="24" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 7)"/>
  <path d="M200 240H252L284 156L330 316L360 240H420" fill="none" stroke="url(#main)" stroke-width="24" stroke-linecap="round" stroke-linejoin="round"/>
  <rect x="200" y="354" width="220" height="20" rx="10" fill="{{ icon_ink }}"/>
</svg>
