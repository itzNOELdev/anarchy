<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Proton Pass</title>
  <desc>Proton Pass's two overlapping leaves, in the main color and the highlight, on a paper tile.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="62" y="58" width="388" height="388" rx="29" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="62" y="58" width="388" height="388" rx="29" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="3"/>
  <rect x="192" y="150" width="170" height="170" rx="38" fill="{{ icon_shadow }}" transform="translate(0 8) rotate(45 277 235)"/>
  <rect x="192" y="150" width="170" height="170" rx="38" fill="{{ icon_mark }}" transform="rotate(45 277 235)"/>
  <rect x="148" y="176" width="148" height="148" rx="34" fill="{{ icon_shadow }}" transform="translate(0 8) rotate(45 222 250)"/>
  <rect x="148" y="176" width="148" height="148" rx="34" fill="url(#main)" transform="rotate(45 222 250)"/>
</svg>
