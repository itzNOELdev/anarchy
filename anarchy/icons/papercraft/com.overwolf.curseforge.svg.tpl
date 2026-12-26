<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>CurseForge</title>
  <desc>CurseForge's anvil in paper on a dark tile, over embers in the highlight.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="62" y="58" width="388" height="388" rx="88" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="62" y="58" width="388" height="388" rx="88" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="3"/>
  <rect x="62" y="330" width="388" height="116" rx="60" fill="url(#main)"/>
  <rect x="62" y="330" width="388" height="50" fill="url(#main)"/>
  <path d="M112 164H190V146H400C392 190 354 214 308 220V256C308 282 326 298 356 306V338H172V306C206 296 220 282 220 256V234C160 230 122 206 112 164Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 9)"/>
  <path d="M112 164H190V146H400C392 190 354 214 308 220V256C308 282 326 298 356 306V338H172V306C206 296 220 282 220 256V234C160 230 122 206 112 164Z" fill-rule="evenodd" fill="{{ icon_paper }}"/>
  <path d="M150 100L160 122L182 132L160 142L150 164L140 142L118 132L140 122Z" fill-rule="evenodd" fill="{{ icon_mark }}"/>
  <path d="M330 84L337 99L352 106L337 113L330 128L323 113L308 106L323 99Z" fill-rule="evenodd" fill="{{ icon_orange }}"/>
</svg>
