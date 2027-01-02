<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Code</title>
  <desc>A folder with a window of code standing out of it.</desc>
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
  <rect x="104" y="80" width="304" height="250" rx="16" fill="{{ icon_shadow }}" transform="translate(0 6)"/>
  <rect x="104" y="80" width="304" height="250" rx="16" fill="{{ icon_paper }}"/>
  <path d="M104 122V96Q104 80 120 80H392Q408 80 408 96V122Z" fill="url(#front)"/>
  <circle cx="130" cy="101" r="8" fill="{{ icon_paper }}"/>
  <circle cx="156" cy="101" r="8" fill="{{ icon_paper }}"/>
  <circle cx="182" cy="101" r="8" fill="{{ icon_paper }}"/>
  <path d="M192 160L146 206L192 252M320 160L366 206L320 252M280 150L232 262" fill="none" stroke="{{ icon_contrast }}" stroke-width="20" stroke-linecap="round" stroke-linejoin="round"/>
  <!-- Front of the folder, lower than a plain one's to show what is inside. -->
  <rect x="84" y="288" width="344" height="134" rx="20" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <rect x="84" y="288" width="344" height="134" rx="20" fill="url(#front)"/>
  <rect x="112" y="374" width="96" height="14" rx="7" fill="{{ icon_shadow }}" opacity=".35"/>
  </g>
</svg>
