<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Screenshots</title>
  <desc>A folder with a picture standing out of it, the corners of a selection around it.</desc>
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
  <rect x="104" y="80" width="304" height="260" rx="14" fill="{{ icon_shadow }}" transform="translate(0 6)"/>
  <rect x="104" y="80" width="304" height="260" rx="14" fill="{{ icon_paper }}"/>
  <path d="M130 142V106H166M346 106H382V142M130 236V300M382 236V300" fill="none" stroke="{{ icon_contrast }}" stroke-width="15" stroke-linecap="round" stroke-linejoin="round"/>
  <rect x="162" y="138" width="188" height="170" rx="10" fill="url(#front)"/>
  <circle cx="308" cy="176" r="17" fill="{{ icon_paper }}"/>
  <path d="M162 262L214 204L252 246L280 220L350 276V308H162Z" fill="{{ icon_contrast }}"/>
  <!-- Front of the folder, lower than a plain one's to show what is inside. -->
  <rect x="84" y="288" width="344" height="134" rx="20" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <rect x="84" y="288" width="344" height="134" rx="20" fill="url(#front)"/>
  <rect x="112" y="374" width="96" height="14" rx="7" fill="{{ icon_shadow }}" opacity=".35"/>
  </g>
</svg>
