<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Connections</title>
  <desc>A globe in the main color with a route across it to another screen.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <circle cx="230" cy="262" r="176" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <circle cx="230" cy="262" r="176" fill="url(#main)"/>
  <path d="M96 178C132 142 178 150 192 184C200 224 156 236 152 268C148 288 112 280 58 290A176 176 0 0 1 96 178ZM262 246C300 236 350 252 372 280L400 306A176 176 0 0 1 290 426C250 410 232 270 262 246Z" fill-rule="evenodd" fill="{{ icon_shadow }}" opacity=".28"/>
  <path d="M112 306C176 290 138 384 206 384H286Q336 384 336 330V250" fill="none" stroke="{{ icon_shadow }}" stroke-width="30" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 7)"/>
  <path d="M112 306C176 290 138 384 206 384H286Q336 384 336 330V250" fill="none" stroke="{{ icon_mark }}" stroke-width="30" stroke-linecap="round" stroke-linejoin="round"/>
  <circle cx="112" cy="306" r="24" fill="{{ icon_shadow }}" transform="translate(0 5)"/>
  <circle cx="112" cy="306" r="24" fill="{{ icon_paper }}"/>
  <circle cx="168" cy="336" r="8" fill="{{ icon_paper }}"/>
  <circle cx="206" cy="384" r="8" fill="{{ icon_paper }}"/>
  <circle cx="252" cy="384" r="8" fill="{{ icon_paper }}"/>
  <circle cx="300" cy="382" r="8" fill="{{ icon_paper }}"/>
  <circle cx="334" cy="344" r="8" fill="{{ icon_paper }}"/>
  <rect x="224" y="62" width="230" height="190" rx="26" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="224" y="62" width="230" height="190" rx="26" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="3"/>
  <path d="M296 104L388 148L348 164L332 204Z" fill-rule="evenodd" fill="{{ icon_shadow }}" stroke="{{ icon_shadow }}" stroke-width="8" stroke-linejoin="round" transform="translate(0 6)"/>
  <path d="M296 104L388 148L348 164L332 204Z" fill-rule="evenodd" fill="{{ icon_paper }}" stroke="{{ icon_paper }}" stroke-width="8" stroke-linejoin="round"/>
</svg>
