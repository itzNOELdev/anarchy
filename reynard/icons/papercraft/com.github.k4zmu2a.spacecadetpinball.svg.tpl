<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Space Cadet Pinball</title>
  <desc>A pinball in the main color, shining, on two flippers in the highlight.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <circle cx="256" cy="196" r="146" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <circle cx="256" cy="196" r="146" fill="url(#main)"/>
  <ellipse cx="206" cy="134" rx="44" ry="30" fill="{{ icon_paper }}" transform="rotate(-35 206 134)"/>
  <path d="M78 330A30 30 0 0 1 104 326L226 398A16 16 0 0 1 212 426L80 384A28 28 0 0 1 78 330Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 9)"/>
  <path d="M78 330A30 30 0 0 1 104 326L226 398A16 16 0 0 1 212 426L80 384A28 28 0 0 1 78 330Z" fill-rule="evenodd" fill="{{ icon_mark }}"/>
  <path d="M434 330A30 30 0 0 0 408 326L286 398A16 16 0 0 0 300 426L432 384A28 28 0 0 0 434 330Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 9)"/>
  <path d="M434 330A30 30 0 0 0 408 326L286 398A16 16 0 0 0 300 426L432 384A28 28 0 0 0 434 330Z" fill-rule="evenodd" fill="{{ icon_mark }}"/>
</svg>
