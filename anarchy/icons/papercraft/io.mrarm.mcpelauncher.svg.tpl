<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Minecraft Bedrock Launcher</title>
  <desc>A block seen from its corner, its top in the main color spilling over dark sides.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <path d="M80 150L256 250V446L80 346Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <path d="M80 150L256 250V446L80 346Z" fill-rule="evenodd" fill="{{ icon_ink }}"/>
  <path d="M432 150L256 250V446L432 346Z" fill-rule="evenodd" fill="{{ icon_edge }}"/>
  <path d="M432 150L256 250V446L432 346Z" fill-rule="evenodd" fill="{{ icon_shadow }}" opacity=".4"/>
  <path d="M256 50L432 150L256 250L80 150Z" fill-rule="evenodd" fill="url(#main)"/>
  <path d="M80 150L256 250V300L221 280V306L186 286V262L150 242V282L115 262V222L80 202Z" fill-rule="evenodd" fill="{{ icon_main_end }}"/>
  <path d="M432 150L256 250V300L291 280V320L326 300V260L362 240V266L397 246V206L432 186Z" fill-rule="evenodd" fill="{{ icon_main }}"/>
  <path d="M124 296L150 311V341L124 326ZM186 356L212 371V401L186 386ZM310 350L336 335V365L310 380ZM380 286L406 271V301L380 316Z" fill-rule="evenodd" fill="{{ icon_shadow }}" opacity=".4"/>
</svg>
