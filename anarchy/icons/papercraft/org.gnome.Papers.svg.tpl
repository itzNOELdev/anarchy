<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Papers</title>
  <desc>A document with a cover in the main color and reading glasses on it.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="98" y="72" width="320" height="360" rx="24" fill="{{ icon_shadow }}" transform="translate(0 9) rotate(8 256 250)"/>
  <rect x="98" y="72" width="320" height="360" rx="24" fill="{{ icon_mark }}" transform="rotate(8 256 250)"/>
  <rect x="88" y="62" width="330" height="384" rx="25" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="88" y="62" width="330" height="384" rx="25" fill="{{ icon_paper }}"/>
  <path d="M88 90Q88 62 116 62H390Q418 62 418 90V226H88Z" fill-rule="evenodd" fill="url(#main)"/>
  <path d="M130 120H290M130 164H230" fill="none" stroke="{{ icon_on_main }}" stroke-width="18" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M130 262H376" fill="none" stroke="{{ icon_ink }}" stroke-width="14" stroke-linecap="round" stroke-linejoin="round" opacity=".6"/>
  <circle cx="186" cy="348" r="46" fill="none" stroke="{{ icon_on_paper }}" stroke-width="18" stroke-linecap="round" stroke-linejoin="round"/>
  <circle cx="322" cy="348" r="46" fill="none" stroke="{{ icon_on_paper }}" stroke-width="18" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M232 340Q254 324 276 340M140 336L122 286M368 336L386 286" fill="none" stroke="{{ icon_on_paper }}" stroke-width="18" stroke-linecap="round" stroke-linejoin="round"/>
</svg>
