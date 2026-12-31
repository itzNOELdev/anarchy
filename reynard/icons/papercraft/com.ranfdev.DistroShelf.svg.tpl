<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>DistroShelf</title>
  <desc>A shelf holding four boxes, in the main color, the highlight, paper and orange.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="72" y="62" width="40" height="384" rx="10" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <rect x="72" y="62" width="40" height="384" rx="10" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="3"/>
  <rect x="400" y="62" width="40" height="384" rx="10" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <rect x="400" y="62" width="40" height="384" rx="10" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="3"/>
  <rect x="130" y="112" width="110" height="96" rx="10" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <rect x="130" y="112" width="110" height="96" rx="10" fill="{{ icon_orange }}"/>
  <rect x="262" y="104" width="124" height="104" rx="10" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <rect x="262" y="104" width="124" height="104" rx="10" fill="url(#main)"/>
  <rect x="130" y="278" width="124" height="112" rx="10" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <rect x="130" y="278" width="124" height="112" rx="10" fill="{{ icon_mark }}"/>
  <rect x="276" y="292" width="110" height="98" rx="10" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <rect x="276" y="292" width="110" height="98" rx="10" fill="{{ icon_paper }}"/>
  <rect x="172" y="112" width="26" height="40" fill="{{ icon_shadow }}" opacity=".35"/>
  <rect x="311" y="104" width="26" height="44" fill="{{ icon_shadow }}" opacity=".35"/>
  <rect x="179" y="278" width="26" height="44" fill="{{ icon_shadow }}" opacity=".35"/>
  <rect x="318" y="292" width="26" height="40" fill="{{ icon_ink }}" opacity=".6"/>
  <rect x="84" y="208" width="344" height="24" rx="6" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <rect x="84" y="208" width="344" height="24" rx="6" fill="{{ icon_ink }}"/>
  <rect x="84" y="390" width="344" height="24" rx="6" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <rect x="84" y="390" width="344" height="24" rx="6" fill="{{ icon_ink }}"/>
</svg>
