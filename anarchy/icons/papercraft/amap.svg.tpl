<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Amap</title>
  <desc>Amap's logo in the theme's colors: its rounded square in the main color with a pale navigation arrow, with a hard shadow.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <g transform="translate(256 256) scale(1.262) translate(-256 -256)">
    <!-- The logo's own drawing, on its 24 unit square. -->
    <g transform="translate(88 88) scale(14)">
      <!-- Its silhouette, as one hard shadow, as Hype's slides. -->
      <g fill="{{ icon_shadow }}" transform="translate(0 .6)">
        <path d="M2.7 1H21.3Q23 1 23 2.7V21.3Q23 23 21.3 23H2.7Q1 23 1 21.3V2.7Q1 1 2.7 1Z"/>
        <path fill-rule="evenodd" d="M2.7 1H21.3Q23 1 23 2.7V21.3Q23 23 21.3 23H2.7Q1 23 1 21.3V2.7Q1 1 2.7 1ZM18.2 5.8L5.6 11.2l5.3 1.9 1.9 5.3z"/>
      </g>
      <!-- What the logo leaves open, pale. -->
      <path fill="{{ icon_on_main }}" d="M2.7 1H21.3Q23 1 23 2.7V21.3Q23 23 21.3 23H2.7Q1 23 1 21.3V2.7Q1 1 2.7 1Z"/>
      <!-- The logo itself. -->
      <path fill="url(#main)" fill-rule="evenodd" d="M2.7 1H21.3Q23 1 23 2.7V21.3Q23 23 21.3 23H2.7Q1 23 1 21.3V2.7Q1 1 2.7 1ZM18.2 5.8L5.6 11.2l5.3 1.9 1.9 5.3z"/>
    </g>
  </g>
</svg>
