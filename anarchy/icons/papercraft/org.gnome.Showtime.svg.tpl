<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Showtime</title>
  <desc>A play mark in the main color with a strip of film along its edge.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <g transform="translate(256 254) scale(1.055) translate(-256 -254)">
    <path d="M118 100Q118 66 150 82L430 232Q460 250 430 268L150 420Q118 438 118 404Z" fill-rule="evenodd" fill="{{ icon_shadow }}" stroke="{{ icon_shadow }}" stroke-width="20" stroke-linejoin="round" transform="translate(0 10)"/>
    <path d="M118 100Q118 66 150 82L430 232Q460 250 430 268L150 420Q118 438 118 404Z" fill-rule="evenodd" fill="url(#main)" stroke="url(#main)" stroke-width="20" stroke-linejoin="round"/>
    <path d="M108 100Q108 60 142 74L196 103V397L142 430Q108 446 108 404Z" fill-rule="evenodd" fill="{{ icon_ink }}"/>
    <rect x="134" y="112" width="34" height="34" rx="7" fill="{{ icon_paper }}"/>
    <rect x="134" y="172" width="34" height="34" rx="7" fill="{{ icon_paper }}"/>
    <rect x="134" y="232" width="34" height="34" rx="7" fill="{{ icon_paper }}"/>
    <rect x="134" y="292" width="34" height="34" rx="7" fill="{{ icon_paper }}"/>
    <rect x="134" y="352" width="34" height="34" rx="7" fill="{{ icon_paper }}"/>
  </g>
</svg>
