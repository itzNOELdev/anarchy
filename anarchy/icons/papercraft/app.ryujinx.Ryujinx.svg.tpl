<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Ryujinx</title>
  <desc>A console's two controllers, one in the main color and one in the highlight, with a hash between them on a dark tile.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="62" y="58" width="388" height="388" rx="88" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="62" y="58" width="388" height="388" rx="88" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="3"/>
  <path d="M212 118L150 142Q122 154 122 186V322Q122 356 152 344L212 320Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <path d="M212 118L150 142Q122 154 122 186V322Q122 356 152 344L212 320Z" fill-rule="evenodd" fill="url(#main)"/>
  <path d="M300 188L360 164Q390 152 390 186V322Q390 354 362 366L300 390Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <path d="M300 188L360 164Q390 152 390 186V322Q390 354 362 366L300 390Z" fill-rule="evenodd" fill="{{ icon_mark }}"/>
  <path d="M244 206L232 304M282 206L270 304M222 236H292M218 274H288" fill="none" stroke="{{ icon_shadow }}" stroke-width="14" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 5)"/>
  <path d="M244 206L232 304M282 206L270 304M222 236H292M218 274H288" fill="none" stroke="{{ icon_paper }}" stroke-width="14" stroke-linecap="round" stroke-linejoin="round"/>
</svg>
