<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Pictures</title>
  <desc>A folder with two photographs standing out of it, a sun over mountains on the one in front.</desc>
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
  <rect x="190" y="86" width="206" height="230" rx="12" fill="{{ icon_shadow }}" transform="translate(0 6) rotate(8 300 200)"/>
  <rect x="190" y="86" width="206" height="230" rx="12" fill="{{ icon_paper }}" transform="rotate(8 300 200)"/>
  <rect x="206" y="102" width="174" height="200" rx="6" fill="{{ icon_mark }}" transform="rotate(8 300 200)"/>
  <rect x="112" y="84" width="236" height="240" rx="12" fill="{{ icon_shadow }}" transform="translate(0 6) rotate(-5 236 200)"/>
  <rect x="112" y="84" width="236" height="240" rx="12" fill="{{ icon_paper }}" transform="rotate(-5 236 200)"/>
  <rect x="130" y="102" width="200" height="206" rx="6" fill="url(#front)" transform="rotate(-5 236 200)"/>
  <circle cx="286" cy="146" r="24" fill="{{ icon_paper }}" transform="rotate(-5 236 200)"/>
  <path d="M130 246L188 172L232 226L262 196L330 266V308H130Z" fill="{{ icon_contrast }}" transform="rotate(-5 236 200)"/>
  <!-- Front of the folder, lower than a plain one's to show what is inside. -->
  <rect x="84" y="288" width="344" height="134" rx="20" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <rect x="84" y="288" width="344" height="134" rx="20" fill="url(#front)"/>
  <rect x="112" y="374" width="96" height="14" rx="7" fill="{{ icon_shadow }}" opacity=".35"/>
  </g>
</svg>
