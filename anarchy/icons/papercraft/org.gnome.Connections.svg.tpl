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
  <path d="M96 178C132 142 178 150 192 184C200 224 156 236 152 268C148 288 112 280 58 290A176 176 0 0 1 96 178Z" fill-rule="evenodd" fill="{{ icon_shadow }}" opacity=".28"/>
  <path d="M130 312C196 296 172 380 236 380H290Q340 380 340 330V250" fill="none" stroke="{{ icon_on_main }}" stroke-width="24" stroke-linecap="round" stroke-linejoin="round"/>
  <circle cx="126" cy="312" r="30" fill="{{ icon_on_main }}"/>
  <rect x="226" y="60" width="228" height="188" rx="28" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="226" y="60" width="228" height="188" rx="28" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="3"/>
  <path d="M300 102L392 146L352 162L336 202Z" fill-rule="evenodd" fill="{{ icon_shadow }}" stroke="{{ icon_shadow }}" stroke-width="8" stroke-linejoin="round" transform="translate(0 7)"/>
  <path d="M300 102L392 146L352 162L336 202Z" fill-rule="evenodd" fill="{{ icon_paper }}" stroke="{{ icon_paper }}" stroke-width="8" stroke-linejoin="round"/>
</svg>
