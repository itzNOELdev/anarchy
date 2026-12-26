<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Trash</title>
  <desc>The bin with its lid off and paper standing over the rim, each piece with a hard shadow, on a transparent background.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <g transform="translate(256 256) scale(1.2) translate(-256 -258)">
  <!-- Paper thrown in, standing over the rim. -->
  <g transform="rotate(-14 200 150)">
    <rect x="146" y="98" width="104" height="120" rx="10" fill="{{ icon_shadow }}" transform="translate(0 6)"/>
    <rect x="146" y="98" width="104" height="120" rx="10" fill="{{ icon_paper }}"/>
    <rect x="164" y="120" width="60" height="12" rx="6" fill="{{ icon_ink }}"/>
  </g>
  <g transform="rotate(12 318 150)">
    <rect x="256" y="84" width="112" height="130" rx="10" fill="{{ icon_shadow }}" transform="translate(0 6)"/>
    <rect x="256" y="84" width="112" height="130" rx="10" fill="{{ icon_paper }}"/>
    <rect x="276" y="108" width="66" height="12" rx="6" fill="{{ icon_ink }}"/>
    <rect x="276" y="132" width="46" height="12" rx="6" fill="{{ icon_ink }}" opacity=".55"/>
  </g>
  <!-- The bin, narrowing to its foot, with three ribs. -->
  <path d="M116 178H396L374 404Q372 424 352 424H160Q140 424 138 404Z" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <path d="M116 178H396L374 404Q372 424 352 424H160Q140 424 138 404Z" fill="url(#main)"/>
  <path d="M190 226L198 376M256 226V376M322 226L314 376" fill="none" stroke="{{ icon_shadow }}" stroke-width="16" stroke-linecap="round" opacity=".4"/>
  <rect x="92" y="164" width="328" height="44" rx="16" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <rect x="92" y="164" width="328" height="44" rx="16" fill="{{ icon_mark }}"/>
  </g>
</svg>
