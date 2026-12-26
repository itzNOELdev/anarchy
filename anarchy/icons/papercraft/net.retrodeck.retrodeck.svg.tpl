<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>RetroDECK</title>
  <desc>RetroDECK's R and D, in the main color and paper, on a dark tile.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="62" y="58" width="388" height="388" rx="88" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="62" y="58" width="388" height="388" rx="88" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="3"/>
  <path d="M214 128H306Q388 128 388 210V290Q388 372 306 372H214" fill="none" stroke="{{ icon_shadow }}" stroke-width="34" stroke-linecap="butt" stroke-linejoin="round" transform="translate(0 8)"/>
  <path d="M214 128H306Q388 128 388 210V290Q388 372 306 372H214" fill="none" stroke="url(#main)" stroke-width="34" stroke-linecap="butt" stroke-linejoin="round"/>
  <path d="M116 186H222Q278 186 278 230Q278 262 244 272L284 324H238L204 278H154V324H116ZM154 218V248H218Q238 248 238 233T218 218Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <path d="M116 186H222Q278 186 278 230Q278 262 244 272L284 324H238L204 278H154V324H116ZM154 218V248H218Q238 248 238 233T218 218Z" fill-rule="evenodd" fill="{{ icon_mark }}"/>
  <rect x="116" y="186" width="38" height="32" fill="{{ icon_paper }}"/>
</svg>
