<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Yazi</title>
  <desc>Yazi's duck: a paper body, the head and wing in the main color and the beak in orange, each piece with a hard shadow.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <g transform="translate(256 256) scale(1.2) translate(-256 -256)">
    <path d="M190 396H232V424Q232 436 220 436H184Q172 436 176 424ZM282 396H324L336 424Q340 436 328 436H290Q282 436 282 428Z" fill="{{ icon_shadow }}" transform="translate(0 7)"/>
    <path d="M190 396H232V424Q232 436 220 436H184Q172 436 176 424ZM282 396H324L336 424Q340 436 328 436H290Q282 436 282 428Z" fill="{{ icon_orange }}"/>
    <path d="M150 200H246C240 236 236 262 262 266C300 268 336 236 372 176C388 150 414 156 412 190C410 286 384 402 268 402H222C140 402 96 340 112 296C122 268 150 252 150 224Z" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
    <path d="M150 200H246C240 236 236 262 262 266C300 268 336 236 372 176C388 150 414 156 412 190C410 286 384 402 268 402H222C140 402 96 340 112 296C122 268 150 252 150 224Z" fill="{{ icon_paper }}"/>
    <path d="M136 128L82 156Q70 163 82 170L146 194Z" fill="{{ icon_shadow }}" transform="translate(0 7)"/>
    <path d="M136 128L82 156Q70 163 82 170L146 194Z" fill="{{ icon_orange }}"/>
    <circle cx="198" cy="156" r="82" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
    <circle cx="198" cy="156" r="82" fill="url(#main)"/>
    <circle cx="174" cy="146" r="14" fill="{{ icon_contrast }}"/>
    <path d="M224 304C270 304 304 288 334 262C346 252 356 262 352 278C340 330 306 356 264 356C226 356 206 304 224 304Z" fill="{{ icon_shadow }}" transform="translate(0 7)"/>
    <path d="M224 304C270 304 304 288 334 262C346 252 356 262 352 278C340 330 306 356 264 356C226 356 206 304 224 304Z" fill="url(#main)"/>
  </g>
</svg>
