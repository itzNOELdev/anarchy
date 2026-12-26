<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Gwenview</title>
  <desc>An eye in the main color with a picture of hills as its pupil.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <path d="M44 254C110 140 180 100 256 100S402 140 468 254C402 368 332 408 256 408S110 368 44 254Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <path d="M44 254C110 140 180 100 256 100S402 140 468 254C402 368 332 408 256 408S110 368 44 254Z" fill-rule="evenodd" fill="url(#main)"/>
  <circle cx="256" cy="254" r="112" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <circle cx="256" cy="254" r="112" fill="{{ icon_paper }}"/>
  <circle cx="300" cy="206" r="20" fill="{{ icon_mark }}"/>
  <path d="M160 312L216 238L252 284L278 254L334 332A112 112 0 0 1 160 312Z" fill-rule="evenodd" fill="{{ icon_ink }}"/>
</svg>
