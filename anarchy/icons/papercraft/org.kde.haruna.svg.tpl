<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Haruna</title>
  <desc>An H cut from two strips of film, in paper on a tile in the main color.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="62" y="58" width="388" height="388" rx="88" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="62" y="58" width="388" height="388" rx="88" fill="url(#main)"/>
  <path d="M132 118H218V214H294V118H380V386H294V286H218V386H132Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 9)"/>
  <path d="M132 118H218V214H294V118H380V386H294V286H218V386H132Z" fill-rule="evenodd" fill="{{ icon_paper }}"/>
  <path d="M152 140H176V164H152ZM152 212H176V236H152ZM152 276H176V300H152ZM152 340H176V364H152ZM336 140H360V164H336ZM336 212H360V236H336ZM336 276H360V300H336ZM336 340H360V364H336Z" fill-rule="evenodd" fill="{{ icon_ink }}"/>
  <path d="M244 231L279 250L244 269Z" fill="{{ icon_mark }}" stroke="{{ icon_mark }}" stroke-width="8" stroke-linejoin="round"/>
</svg>
