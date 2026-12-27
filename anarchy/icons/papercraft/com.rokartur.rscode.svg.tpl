<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>RSCode</title>
  <desc>RSCode's leaning figure on its own, in the theme's colors with its eyes in the highlight, with a hard shadow.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
    <rect id="logo" x="322" y="172" width="380" height="680" rx="120" transform="skewX(-10) translate(90 0)"/>
  </defs>
  <!-- The logo's own drawing, on its 1024 unit square. -->
  <g transform="translate(256 256) scale(0.62) translate(-512 -512)">
    <use href="#logo" fill="{{ icon_shadow }}" transform="translate(0 16)"/>
    <use href="#logo" fill="url(#main)"/>
    <g fill="{{ icon_on_main }}" transform="skewX(-10) translate(90 0)">
      <rect x="436" y="350" width="68" height="88" rx="14"/>
      <rect x="560" y="350" width="68" height="88" rx="14"/>
    </g>
  </g>
</svg>
