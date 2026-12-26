<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>melonDS</title>
  <desc>A slice of melon turned on its corner, with a two-screen console cut into it.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="108" y="102" width="296" height="296" rx="58" fill="{{ icon_shadow }}" transform="translate(0 10) rotate(45 256 250)"/>
  <rect x="108" y="102" width="296" height="296" rx="58" fill="url(#main)" transform="rotate(45 256 250)"/>
  <rect x="132" y="126" width="248" height="248" rx="44" fill="{{ icon_paper }}" transform="rotate(45 256 250)"/>
  <rect x="146" y="140" width="220" height="220" rx="34" fill="{{ icon_red }}" transform="rotate(45 256 250)"/>
  <rect x="200" y="164" width="112" height="74" rx="12" fill="{{ icon_contrast }}" opacity=".85"/>
  <rect x="200" y="260" width="112" height="74" rx="12" fill="{{ icon_contrast }}" opacity=".85"/>
  <rect x="220" y="180" width="72" height="42" rx="6" fill="{{ icon_paper }}"/>
  <rect x="220" y="276" width="72" height="42" rx="6" fill="{{ icon_paper }}"/>
  <ellipse cx="162" cy="250" rx="8" ry="14" fill="{{ icon_contrast }}"/>
  <ellipse cx="350" cy="250" rx="8" ry="14" fill="{{ icon_contrast }}"/>
  <ellipse cx="256" cy="126" rx="8" ry="14" fill="{{ icon_contrast }}"/>
  <ellipse cx="256" cy="374" rx="8" ry="14" fill="{{ icon_contrast }}"/>
</svg>
