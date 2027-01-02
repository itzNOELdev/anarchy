<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>School</title>
  <desc>A folder with a graduation cap on top of its papers.</desc>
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
  <path d="M170 196H342V292H170Z" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <path d="M170 196H342V292H170Z" fill="{{ icon_paper }}"/>
  <path d="M256 112L412 180L256 248L100 180Z" fill="{{ icon_shadow }}" stroke="{{ icon_contrast }}" stroke-width="10" stroke-linejoin="round" transform="translate(0 9)"/>
  <path d="M256 112L412 180L256 248L100 180Z" fill="{{ icon_contrast }}" stroke="{{ icon_contrast }}" stroke-width="10" stroke-linejoin="round"/>
  <path d="M256 180L372 206V252" fill="none" stroke="{{ icon_orange }}" stroke-width="11" stroke-linecap="round" stroke-linejoin="round"/>
  <rect x="358" y="246" width="28" height="40" rx="6" fill="{{ icon_orange }}"/>
  <!-- Front of the folder, lower than a plain one's to show what is inside. -->
  <rect x="84" y="288" width="344" height="134" rx="20" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <rect x="84" y="288" width="344" height="134" rx="20" fill="url(#front)"/>
  <rect x="112" y="374" width="96" height="14" rx="7" fill="{{ icon_shadow }}" opacity=".35"/>
  </g>
</svg>
