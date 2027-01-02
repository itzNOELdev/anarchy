<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Books</title>
  <desc>A folder with four books standing in it.</desc>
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
  <rect x="112" y="100" width="62" height="250" rx="8" fill="{{ icon_shadow }}" transform="translate(0 6)"/>
  <rect x="112" y="100" width="62" height="250" rx="8" fill="{{ icon_paper }}"/>
  <rect x="112" y="130" width="62" height="12" rx="0" fill="{{ icon_ink }}"/>
  <rect x="112" y="154" width="62" height="12" rx="0" fill="{{ icon_ink }}"/>
  <rect x="180" y="78" width="52" height="250" rx="8" fill="{{ icon_shadow }}" transform="translate(0 6)"/>
  <rect x="180" y="78" width="52" height="250" rx="8" fill="{{ icon_orange }}"/>
  <rect x="180" y="108" width="52" height="12" rx="0" fill="{{ icon_paper }}"/>
  <rect x="180" y="132" width="52" height="12" rx="0" fill="{{ icon_paper }}"/>
  <rect x="238" y="112" width="66" height="250" rx="8" fill="{{ icon_shadow }}" transform="translate(0 6)"/>
  <rect x="238" y="112" width="66" height="250" rx="8" fill="{{ icon_contrast }}"/>
  <rect x="238" y="142" width="66" height="12" rx="0" fill="{{ icon_paper }}"/>
  <rect x="238" y="166" width="66" height="12" rx="0" fill="{{ icon_paper }}"/>
  <rect x="326" y="92" width="58" height="250" rx="8" fill="{{ icon_shadow }}" transform="translate(0 6) rotate(8 356 288)"/>
  <rect x="326" y="92" width="58" height="250" rx="8" fill="{{ icon_paper }}" transform="rotate(8 356 288)"/>
  <rect x="326" y="122" width="58" height="12" rx="0" fill="url(#front)" transform="rotate(8 356 288)"/>
  <rect x="326" y="146" width="58" height="12" rx="0" fill="url(#front)" transform="rotate(8 356 288)"/>
  <!-- Front of the folder, lower than a plain one's to show what is inside. -->
  <rect x="84" y="288" width="344" height="134" rx="20" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <rect x="84" y="288" width="344" height="134" rx="20" fill="url(#front)"/>
  <rect x="112" y="374" width="96" height="14" rx="7" fill="{{ icon_shadow }}" opacity=".35"/>
  </g>
</svg>
