<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Text Pieces</title>
  <desc>A pocket knife in the main color with two blades in paper.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <g transform="translate(290 250) scale(1.05) translate(-256 -250)">
    <path d="M286 250C200 220 110 140 92 52C176 76 270 130 330 214Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
    <path d="M286 250C200 220 110 140 92 52C176 76 270 130 330 214Z" fill-rule="evenodd" fill="{{ icon_paper }}"/>
    <path d="M250 292C180 296 110 274 60 212L92 196H168V230L224 236L284 262Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
    <path d="M250 292C180 296 110 274 60 212L92 196H168V230L224 236L284 262Z" fill-rule="evenodd" fill="{{ icon_paper }}"/>
    <rect x="206" y="188" width="130" height="304" rx="65" fill="{{ icon_shadow }}" transform="translate(0 10) rotate(45 271 300)"/>
    <rect x="206" y="188" width="130" height="304" rx="65" fill="url(#main)" transform="rotate(45 271 300)"/>
    <circle cx="342" cy="200" r="20" fill="{{ icon_mark }}"/>
    <path d="M192 340V400M166 355L218 385M218 355L166 385" fill="none" stroke="{{ icon_on_main }}" stroke-width="13" stroke-linecap="round" stroke-linejoin="round"/>
  </g>
</svg>
