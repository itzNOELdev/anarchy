<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Videos</title>
  <desc>A folder with an open clapperboard standing out of it.</desc>
  <defs>
    <linearGradient id="front" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_folder }}"/>
      <stop offset="1" stop-color="{{ icon_folder_end }}"/>
    </linearGradient>
  </defs>
  <g transform="translate(256 256) scale(1.2) translate(-256 -260)">
  <!-- Back of the folder with its tab; one hard shadow, as Hype's slides. -->
  <path d="M84 118Q84 98 104 98H196Q206 98 212 106L226 126H408Q428 126 428 146V392Q428 412 408 412H104Q84 412 84 392Z" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <path d="M84 118Q84 98 104 98H196Q206 98 212 106L226 126H408Q428 126 428 146V392Q428 412 408 412H104Q84 412 84 392Z" fill="{{ icon_folder_back }}"/>
  <!-- What is inside. -->
  <rect x="122" y="160" width="268" height="170" rx="12" fill="{{ icon_shadow }}" transform="translate(0 6)"/>
  <rect x="122" y="160" width="268" height="170" rx="12" fill="{{ icon_paper }}"/>
  <path d="M168 160H202L184 196H150ZM236 160H270L252 196H218ZM304 160H338L320 196H286Z" fill="{{ icon_contrast }}"/>
  <rect x="122" y="196" width="268" height="6" fill="{{ icon_contrast }}"/>
  <path d="M232 218L290 246L232 274Z" fill="{{ icon_orange }}" stroke="{{ icon_orange }}" stroke-width="10" stroke-linejoin="round"/>
  <rect x="122" y="112" width="268" height="38" rx="10" fill="{{ icon_shadow }}" transform="translate(0 6) rotate(-9 128 160)"/>
  <rect x="122" y="112" width="268" height="38" rx="10" fill="{{ icon_paper }}" transform="rotate(-9 128 160)"/>
  <path d="M168 112H202L184 150H150ZM236 112H270L252 150H218ZM304 112H338L320 150H286Z" fill="{{ icon_contrast }}" transform="rotate(-9 128 160)"/>
  <!-- Front of the folder, lower than a plain one's to show what is inside. -->
  <rect x="84" y="288" width="344" height="134" rx="20" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <rect x="84" y="288" width="344" height="134" rx="20" fill="url(#front)"/>
  <rect x="112" y="374" width="96" height="14" rx="7" fill="{{ icon_shadow }}" opacity=".35"/>
  </g>
</svg>
