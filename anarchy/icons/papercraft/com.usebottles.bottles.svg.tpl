<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Bottles</title>
  <desc>Three bottles in the highlight, paper and the main color.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <g transform="translate(256 254) scale(1.024) translate(-256 -254)">
    <path d="M104 82H148V130Q184 160 184 210V414Q184 436 162 436H90Q68 436 68 414V210Q68 160 104 130Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
    <path d="M104 82H148V130Q184 160 184 210V414Q184 436 162 436H90Q68 436 68 414V210Q68 160 104 130Z" fill-rule="evenodd" fill="{{ icon_mark }}"/>
    <rect x="98" y="62" width="56" height="36" rx="10" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
    <rect x="98" y="62" width="56" height="36" rx="10" fill="{{ icon_orange }}"/>
    <rect x="68" y="238" width="116" height="100" fill="{{ icon_paper }}"/>
    <circle cx="126" cy="288" r="30" fill="url(#main)"/>
    <path d="M222 104H282V148Q306 174 306 214V414Q306 436 284 436H220Q198 436 198 414V214Q198 174 222 148Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
    <path d="M222 104H282V148Q306 174 306 214V414Q306 436 284 436H220Q198 436 198 414V214Q198 174 222 148Z" fill-rule="evenodd" fill="{{ icon_paper }}"/>
    <rect x="218" y="84" width="68" height="34" rx="10" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
    <rect x="218" y="84" width="68" height="34" rx="10" fill="{{ icon_ink }}"/>
    <path d="M252 236C284 280 288 292 288 308A36 36 0 0 1 216 308C216 292 220 280 252 236Z" fill-rule="evenodd" fill="url(#main)"/>
    <path d="M322 176H444V414Q444 436 422 436H344Q322 436 322 414Z" fill-rule="evenodd" fill="{{ icon_shadow }}" stroke="{{ icon_shadow }}" stroke-width="8" stroke-linejoin="round" transform="translate(0 8)"/>
    <path d="M322 176H444V414Q444 436 422 436H344Q322 436 322 414Z" fill-rule="evenodd" fill="url(#main)" stroke="url(#main)" stroke-width="8" stroke-linejoin="round"/>
    <rect x="330" y="140" width="106" height="34" rx="10" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
    <rect x="330" y="140" width="106" height="34" rx="10" fill="{{ icon_ink }}"/>
    <rect x="346" y="214" width="18" height="140" rx="9" fill="{{ icon_paper }}" opacity=".6"/>
  </g>
</svg>
