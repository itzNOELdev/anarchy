<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Shotcut</title>
  <desc>A strip of film in the main color with a playhead in the highlight.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="60" y="160" width="392" height="196" rx="40" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="60" y="160" width="392" height="196" rx="40" fill="url(#main)"/>
  <rect x="60" y="250" width="392" height="106" rx="40" fill="{{ icon_shadow }}" opacity=".18"/>
  <rect x="92" y="184" width="34" height="24" rx="6" fill="{{ icon_paper }}"/>
  <rect x="92" y="308" width="34" height="24" rx="6" fill="{{ icon_paper }}"/>
  <rect x="386" y="184" width="34" height="24" rx="6" fill="{{ icon_paper }}"/>
  <rect x="386" y="308" width="34" height="24" rx="6" fill="{{ icon_paper }}"/>
  <path d="M186 60H326L270 146V438H242V146Z" fill-rule="evenodd" fill="{{ icon_shadow }}" stroke="{{ icon_shadow }}" stroke-width="10" stroke-linejoin="round" transform="translate(0 9)"/>
  <path d="M186 60H326L270 146V438H242V146Z" fill-rule="evenodd" fill="{{ icon_mark }}" stroke="{{ icon_mark }}" stroke-width="10" stroke-linejoin="round"/>
</svg>
