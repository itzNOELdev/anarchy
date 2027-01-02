<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Games</title>
  <desc>A folder with a game controller standing out of it.</desc>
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
  <path d="M178 112Q194 112 204 122H308Q318 112 334 112Q390 112 402 172L420 300H92L110 172Q122 112 178 112Z" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <path d="M178 112Q194 112 204 122H308Q318 112 334 112Q390 112 402 172L420 300H92L110 172Q122 112 178 112Z" fill="{{ icon_paper }}"/>
  <path d="M166 150H194V176H220V204H194V230H166V204H140V176H166Z" fill="{{ icon_contrast }}"/>
  <circle cx="332" cy="154" r="15" fill="url(#front)"/>
  <circle cx="332" cy="226" r="15" fill="url(#front)"/>
  <circle cx="296" cy="190" r="15" fill="{{ icon_mark }}"/>
  <circle cx="368" cy="190" r="15" fill="{{ icon_mark }}"/>
  <rect x="234" y="160" width="18" height="10" rx="5" fill="{{ icon_ink }}"/>
  <rect x="260" y="160" width="18" height="10" rx="5" fill="{{ icon_ink }}"/>
  <circle cx="214" cy="254" r="22" fill="{{ icon_contrast }}"/>
  <circle cx="298" cy="254" r="22" fill="{{ icon_contrast }}"/>
  <!-- Front of the folder, lower than a plain one's to show what is inside. -->
  <rect x="84" y="288" width="344" height="134" rx="20" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <rect x="84" y="288" width="344" height="134" rx="20" fill="url(#front)"/>
  <rect x="112" y="374" width="96" height="14" rx="7" fill="{{ icon_shadow }}" opacity=".35"/>
  </g>
</svg>
