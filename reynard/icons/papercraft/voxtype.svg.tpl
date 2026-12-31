<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Voxtype</title>
  <desc>Voxtype's microphone: the stand in the highlight and the capsule in the main color, with hard shadows.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <g transform="translate(256 256) scale(1.168) translate(-256 -256)">
    <path d="M136 222V236A120 120 0 0 0 376 236V222M256 356V420M196 420H316" transform="translate(0 8)" fill="none" stroke="{{ icon_shadow }}" stroke-width="40" stroke-linecap="round" stroke-linejoin="round"/>
    <path d="M136 222V236A120 120 0 0 0 376 236V222M256 356V420M196 420H316" fill="none" stroke="{{ icon_mark }}" stroke-width="40" stroke-linecap="round" stroke-linejoin="round"/>
    <rect x="190" y="72" width="132" height="220" rx="66" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
    <rect x="190" y="72" width="132" height="220" rx="66" fill="url(#main)"/>
    <rect x="224" y="126" width="64" height="14" rx="7" fill="{{ icon_on_main }}"/>
    <rect x="224" y="156" width="64" height="14" rx="7" fill="{{ icon_on_main }}"/>
    <rect x="224" y="186" width="64" height="14" rx="7" fill="{{ icon_on_main }}"/>
  </g>
</svg>
