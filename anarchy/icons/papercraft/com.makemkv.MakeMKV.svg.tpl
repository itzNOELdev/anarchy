<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>MakeMKV</title>
  <desc>A disc in the main color with MKV across it.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <circle cx="256" cy="250" r="194" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <circle cx="256" cy="250" r="194" fill="url(#main)"/>
  <circle cx="256" cy="250" r="70" fill="{{ icon_paper }}" opacity=".45"/>
  <circle cx="256" cy="250" r="30" fill="{{ icon_contrast }}"/>
  <path d="M256 250L322.4 67.7A194 194 0 0 1 404.6 125.3Z" fill="{{ icon_paper }}" opacity=".35"/>
  <path d="M256 250L189.6 432.3A194 194 0 0 1 107.4 374.7Z" fill="{{ icon_paper }}" opacity=".35"/>
  <rect x="84" y="196" width="344" height="108" rx="20" fill="{{ icon_shadow }}" transform="translate(0 9)"/>
  <rect x="84" y="196" width="344" height="108" rx="20" fill="{{ icon_contrast }}"/>
  <path d="M188.1 281 173.2 232.4H172.9Q172.9 234.1 173.1 237.6Q173.3 241.1 173.5 245Q173.6 249 173.6 252.2V281H161.9V219H179.8L194.5 266.4H194.7L210.3 219H228.2V281H215.9V251.6Q215.9 248.7 216.1 244.9Q216.2 241.1 216.3 237.6Q216.4 234.2 216.5 232.5H216.2L200.2 281ZM293.6 281H278.7L262.5 254.9L256.9 258.9V281H243.8V219H256.9V247.4Q258.2 245.6 259.5 243.7Q260.8 241.9 262.1 240.1L278.9 219H293.5L271.8 246.4ZM350.1 219 329 281H314.7L293.6 219H306.9L318.6 255.9Q318.9 256.9 319.6 259.4Q320.2 262 320.9 264.8Q321.6 267.6 321.9 269.5Q322.1 267.6 322.8 264.8Q323.4 262 324.1 259.4Q324.8 256.9 325.1 255.9L336.8 219Z" fill="{{ icon_paper }}"/>
</svg>
