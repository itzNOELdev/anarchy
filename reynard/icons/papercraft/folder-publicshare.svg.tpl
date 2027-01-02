<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Public</title>
  <desc>A folder with three people standing in it.</desc>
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
  <path d="M117.16 331.79999999999995V267.84Q117.16 221.92 168 221.92Q218.84 221.92 218.84 267.84V331.79999999999995Z" fill="{{ icon_shadow }}" transform="translate(0 6)"/>
  <path d="M117.16 331.79999999999995V267.84Q117.16 221.92 168 221.92Q218.84 221.92 218.84 267.84V331.79999999999995Z" fill="url(#front)"/>
  <circle cx="168" cy="176" r="32.8" fill="{{ icon_shadow }}" transform="translate(0 6)"/>
  <circle cx="168" cy="176" r="32.8" fill="url(#front)"/>
  <path d="M293.16 331.79999999999995V267.84Q293.16 221.92 344 221.92Q394.84 221.92 394.84 267.84V331.79999999999995Z" fill="{{ icon_shadow }}" transform="translate(0 6)"/>
  <path d="M293.16 331.79999999999995V267.84Q293.16 221.92 344 221.92Q394.84 221.92 394.84 267.84V331.79999999999995Z" fill="url(#front)"/>
  <circle cx="344" cy="176" r="32.8" fill="{{ icon_shadow }}" transform="translate(0 6)"/>
  <circle cx="344" cy="176" r="32.8" fill="url(#front)"/>
  <path d="M186.56 338.8V251.44Q186.56 188.72 256 188.72Q325.44 188.72 325.44 251.44V338.8Z" fill="{{ icon_shadow }}" transform="translate(0 6)"/>
  <path d="M186.56 338.8V251.44Q186.56 188.72 256 188.72Q325.44 188.72 325.44 251.44V338.8Z" fill="{{ icon_paper }}"/>
  <circle cx="256" cy="126" r="44.800000000000004" fill="{{ icon_shadow }}" transform="translate(0 6)"/>
  <circle cx="256" cy="126" r="44.800000000000004" fill="{{ icon_paper }}"/>
  <!-- Front of the folder, lower than a plain one's to show what is inside. -->
  <rect x="84" y="288" width="344" height="134" rx="20" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <rect x="84" y="288" width="344" height="134" rx="20" fill="url(#front)"/>
  <rect x="112" y="374" width="96" height="14" rx="7" fill="{{ icon_shadow }}" opacity=".35"/>
  </g>
</svg>
