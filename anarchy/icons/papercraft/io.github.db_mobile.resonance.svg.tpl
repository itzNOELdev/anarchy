<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Resonance</title>
  <desc>Arcs of sound around a dot, in orange, the main color and paper on a dark tile.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="62" y="58" width="388" height="388" rx="88" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="62" y="58" width="388" height="388" rx="88" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="3"/>
  <path d="M279.6 116.1A136 136 0 1 1 128.2 296.5" fill="none" stroke="{{ icon_orange }}" stroke-width="28" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M169.3 234.7A88 88 0 1 1 338.7 280.1" fill="none" stroke="url(#main)" stroke-width="28" stroke-linecap="round" stroke-linejoin="round"/>
  <circle cx="256" cy="250" r="42" fill="{{ icon_paper }}"/>
</svg>
