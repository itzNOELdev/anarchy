<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Desktop</title>
  <desc>A folder with a screen standing out of it, a window open on it.</desc>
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
  <rect x="114" y="82" width="284" height="240" rx="18" fill="{{ icon_shadow }}" transform="translate(0 6)"/>
  <rect x="114" y="82" width="284" height="240" rx="18" fill="{{ icon_paper }}"/>
  <rect x="132" y="100" width="248" height="210" rx="8" fill="url(#front)"/>
  <rect x="162" y="128" width="150" height="112" rx="10" fill="{{ icon_shadow }}" transform="translate(0 6)"/>
  <rect x="162" y="128" width="150" height="112" rx="10" fill="{{ icon_paper }}"/>
  <path d="M162 152V138Q162 128 172 128H302Q312 128 312 138V152Z" fill="{{ icon_mark }}"/>
  <rect x="180" y="172" width="92" height="12" rx="6" fill="{{ icon_ink }}"/>
  <rect x="180" y="198" width="64" height="12" rx="6" fill="{{ icon_ink }}"/>
  <rect x="274" y="192" width="84" height="112" rx="10" fill="{{ icon_shadow }}" transform="translate(0 6)"/>
  <rect x="274" y="192" width="84" height="112" rx="10" fill="{{ icon_mark }}"/>
  <!-- Front of the folder, lower than a plain one's to show what is inside. -->
  <rect x="84" y="288" width="344" height="134" rx="20" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <rect x="84" y="288" width="344" height="134" rx="20" fill="url(#front)"/>
  <rect x="112" y="374" width="96" height="14" rx="7" fill="{{ icon_shadow }}" opacity=".35"/>
  </g>
</svg>
