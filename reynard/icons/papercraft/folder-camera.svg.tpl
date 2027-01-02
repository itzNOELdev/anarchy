<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Camera</title>
  <desc>A folder with a camera standing out of it.</desc>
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
  <path d="M198 96Q202 84 214 84H298Q310 84 314 96L324 122H384Q408 122 408 146V330H104V146Q104 122 128 122H188Z" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <path d="M198 96Q202 84 214 84H298Q310 84 314 96L324 122H384Q408 122 408 146V330H104V146Q104 122 128 122H188Z" fill="{{ icon_paper }}"/>
  <circle cx="256" cy="206" r="72" fill="{{ icon_shadow }}" transform="translate(0 6)"/>
  <circle cx="256" cy="206" r="72" fill="{{ icon_contrast }}"/>
  <circle cx="256" cy="206" r="50" fill="url(#front)"/>
  <circle cx="256" cy="206" r="24" fill="{{ icon_contrast }}"/>
  <circle cx="238" cy="186" r="11" fill="{{ icon_paper }}"/>
  <rect x="346" y="146" width="38" height="20" rx="8" fill="{{ icon_orange }}"/>
  <rect x="128" y="146" width="38" height="14" rx="7" fill="{{ icon_ink }}"/>
  <!-- Front of the folder, lower than a plain one's to show what is inside. -->
  <rect x="84" y="288" width="344" height="134" rx="20" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <rect x="84" y="288" width="344" height="134" rx="20" fill="url(#front)"/>
  <rect x="112" y="374" width="96" height="14" rx="7" fill="{{ icon_shadow }}" opacity=".35"/>
  </g>
</svg>
