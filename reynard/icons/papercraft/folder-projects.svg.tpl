<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Projects</title>
  <desc>A folder with a plan, a ruler and a pencil standing out of it.</desc>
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
  <rect x="110" y="88" width="196" height="240" rx="12" fill="{{ icon_shadow }}" transform="translate(0 6) rotate(-4 220 200)"/>
  <rect x="110" y="88" width="196" height="240" rx="12" fill="{{ icon_paper }}" transform="rotate(-4 220 200)"/>
  <rect x="124" y="102" width="168" height="214" rx="5" fill="url(#front)" transform="rotate(-4 220 200)"/>
  <path d="M152 250V176L208 134L264 176V250M188 250V206H228V250" fill="none" stroke="{{ icon_paper }}" stroke-width="11" stroke-linecap="round" stroke-linejoin="round" transform="rotate(-4 220 200)"/>
  <path d="M140 270H276" fill="none" stroke="{{ icon_paper }}" stroke-width="7" stroke-linecap="round" stroke-linejoin="round" stroke-dasharray="14 12" transform="rotate(-4 220 200)"/>
  <rect x="312" y="82" width="44" height="250" rx="7" fill="{{ icon_shadow }}" transform="translate(0 6)"/>
  <rect x="312" y="82" width="44" height="250" rx="7" fill="{{ icon_paper }}"/>
  <path d="M313 108H334M313 132H326M313 156H334M313 180H326M313 204H334M313 228H326M313 252H334M313 276H326" fill="none" stroke="{{ icon_contrast }}" stroke-width="7" stroke-linecap="butt" stroke-linejoin="round"/>
  <path d="M368 140L387 96L406 140V330H368Z" fill="{{ icon_shadow }}" transform="translate(0 6)"/>
  <path d="M368 140L387 96L406 140V330H368Z" fill="{{ icon_paper }}"/>
  <path d="M368 140H406V330H368Z" fill="{{ icon_orange }}"/>
  <path d="M380 112L387 96L394 112Z" fill="{{ icon_contrast }}"/>
  <!-- Front of the folder, lower than a plain one's to show what is inside. -->
  <rect x="84" y="288" width="344" height="134" rx="20" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <rect x="84" y="288" width="344" height="134" rx="20" fill="url(#front)"/>
  <rect x="112" y="374" width="96" height="14" rx="7" fill="{{ icon_shadow }}" opacity=".35"/>
  </g>
</svg>
