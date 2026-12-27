<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Rufin</title>
  <desc>A record player in the main color, its record dark and its arm in the highlight.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="60" y="66" width="392" height="372" rx="28" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="60" y="66" width="392" height="372" rx="28" fill="url(#main)"/>
  <circle cx="220" cy="252" r="142" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <circle cx="220" cy="252" r="142" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="3"/>
  <circle cx="220" cy="252" r="112" fill="none" stroke="{{ icon_edge }}" stroke-width="5" stroke-linecap="round" stroke-linejoin="round" opacity=".7"/>
  <circle cx="220" cy="252" r="84" fill="none" stroke="{{ icon_edge }}" stroke-width="5" stroke-linecap="round" stroke-linejoin="round" opacity=".7"/>
  <circle cx="220" cy="252" r="50" fill="{{ icon_paper }}"/>
  <circle cx="220" cy="252" r="14" fill="{{ icon_mark }}"/>
  <path d="M400 122V262L324 330" fill="none" stroke="{{ icon_shadow }}" stroke-width="20" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 8)"/>
  <path d="M400 122V262L324 330" fill="none" stroke="{{ icon_mark }}" stroke-width="20" stroke-linecap="round" stroke-linejoin="round"/>
  <circle cx="400" cy="122" r="30" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <circle cx="400" cy="122" r="30" fill="{{ icon_paper }}"/>
  <circle cx="400" cy="122" r="11" fill="{{ icon_ink }}"/>
  <rect x="296" y="312" width="48" height="34" rx="8" fill="{{ icon_shadow }}" transform="translate(0 6) rotate(-42 320 329)"/>
  <rect x="296" y="312" width="48" height="34" rx="8" fill="{{ icon_mark }}" transform="rotate(-42 320 329)"/>
  <circle cx="398" cy="388" r="16" fill="{{ icon_shadow }}" transform="translate(0 5)"/>
  <circle cx="398" cy="388" r="16" fill="{{ icon_paper }}"/>
</svg>
