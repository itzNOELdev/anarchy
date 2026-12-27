<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Refine</title>
  <desc>A panel of settings in paper: a slider, a switch and a checked box.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <g transform="translate(256 254) scale(1.019) translate(-256 -254)">
    <rect x="120" y="60" width="272" height="80" rx="24" fill="{{ icon_shadow }}" transform="translate(0 6)"/>
    <rect x="120" y="60" width="272" height="80" rx="24" fill="{{ icon_ink }}"/>
    <rect x="66" y="96" width="380" height="346" rx="26" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
    <rect x="66" y="96" width="380" height="346" rx="26" fill="{{ icon_paper }}"/>
    <rect x="66" y="96" width="380" height="44" rx="22" fill="{{ icon_ink }}" opacity=".25"/>
    <rect x="106" y="204" width="300" height="18" rx="9" fill="{{ icon_ink }}" opacity=".5"/>
    <rect x="106" y="204" width="170" height="18" rx="9" fill="url(#main)"/>
    <circle cx="276" cy="213" r="30" fill="{{ icon_shadow }}" transform="translate(0 7)"/>
    <circle cx="276" cy="213" r="30" fill="{{ icon_paper }}"/>
    <circle cx="276" cy="213" r="13" fill="{{ icon_ink }}"/>
    <rect x="104" y="294" width="150" height="78" rx="39" fill="{{ icon_shadow }}" transform="translate(0 6)"/>
    <rect x="104" y="294" width="150" height="78" rx="39" fill="url(#main)"/>
    <circle cx="214" cy="333" r="28" fill="{{ icon_paper }}"/>
    <rect x="300" y="290" width="88" height="88" rx="18" fill="{{ icon_shadow }}" transform="translate(0 6)"/>
    <rect x="300" y="290" width="88" height="88" rx="18" fill="{{ icon_mark }}"/>
    <path d="M322 334L340 354L368 316" fill="none" stroke="{{ icon_paper }}" stroke-width="16" stroke-linecap="round" stroke-linejoin="round"/>
  </g>
</svg>
