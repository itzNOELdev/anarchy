<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Sober</title>
  <desc>A tilted tile in the main color, split across, with a square at its middle.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="84" y="78" width="344" height="344" rx="28" fill="{{ icon_shadow }}" transform="translate(0 10) rotate(15 256 250)"/>
  <rect x="84" y="78" width="344" height="344" rx="28" fill="url(#main)" transform="rotate(15 256 250)"/>
  <path d="M84 236H200V264H84ZM312 236H428V264H312Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="rotate(15 256 250)"/>
  <rect x="200" y="194" width="112" height="112" rx="14" fill="{{ icon_shadow }}" transform="translate(0 8) rotate(15 256 250)"/>
  <rect x="200" y="194" width="112" height="112" rx="14" fill="{{ icon_mark }}" transform="rotate(15 256 250)"/>
  <rect x="232" y="226" width="48" height="48" rx="6" fill="{{ icon_on_main }}" transform="rotate(15 256 250)"/>
</svg>
