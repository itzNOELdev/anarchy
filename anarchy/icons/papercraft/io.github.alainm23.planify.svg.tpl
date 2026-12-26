<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Planify</title>
  <desc>A checked sheet of paper in front of two cards, in the main color and the highlight.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="170" y="82" width="250" height="330" rx="24" fill="{{ icon_shadow }}" transform="translate(0 8) rotate(18 295 247)"/>
  <rect x="170" y="82" width="250" height="330" rx="24" fill="{{ icon_mark }}" transform="rotate(18 295 247)"/>
  <rect x="142" y="74" width="250" height="340" rx="24" fill="{{ icon_shadow }}" transform="translate(0 8) rotate(9 267 244)"/>
  <rect x="142" y="74" width="250" height="340" rx="24" fill="url(#main)" transform="rotate(9 267 244)"/>
  <rect x="78" y="70" width="264" height="366" rx="24" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="78" y="70" width="264" height="366" rx="24" fill="{{ icon_paper }}"/>
  <path d="M146 262L192 312L282 184" fill="none" stroke="{{ icon_contrast }}" stroke-width="30" stroke-linecap="round" stroke-linejoin="round"/>
  <rect x="112" y="104" width="120" height="14" rx="7" fill="{{ icon_ink }}" opacity=".6"/>
  <rect x="112" y="378" width="196" height="14" rx="7" fill="{{ icon_ink }}" opacity=".6"/>
</svg>
