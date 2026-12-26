<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Kooha</title>
  <desc>A screen in the main color with a camera in paper between its corners.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="50" y="84" width="412" height="336" rx="34" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="50" y="84" width="412" height="336" rx="34" fill="{{ icon_paper }}"/>
  <rect x="76" y="110" width="360" height="272" rx="16" fill="url(#main)"/>
  <path d="M104 170V138H136M376 138H408V170M408 322V354H376M136 354H104V322" fill="none" stroke="{{ icon_paper }}" stroke-width="14" stroke-linecap="round" stroke-linejoin="round" opacity=".75"/>
  <rect x="178" y="196" width="112" height="100" rx="18" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <rect x="178" y="196" width="112" height="100" rx="18" fill="{{ icon_paper }}"/>
  <path d="M302 232L344 206V286L302 260Z" fill-rule="evenodd" fill="{{ icon_shadow }}" stroke="{{ icon_shadow }}" stroke-width="8" stroke-linejoin="round" transform="translate(0 8)"/>
  <path d="M302 232L344 206V286L302 260Z" fill-rule="evenodd" fill="{{ icon_paper }}" stroke="{{ icon_paper }}" stroke-width="8" stroke-linejoin="round"/>
  <circle cx="234" cy="246" r="28" fill="{{ icon_mark }}"/>
</svg>
