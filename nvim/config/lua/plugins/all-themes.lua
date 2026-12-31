return {
	-- Every theme is drawn by aether from its own palette, through
	-- reynard/default/themed/neovim.lua.tpl. Installed here but not applied, so
	-- the first launch needs no clone.
	--
	-- Name and branch must match that template's spec: lazy merges specs by url
	-- and lets an explicit name rename the merged plugin, so any other spelling
	-- here would ship a directory the theme then renames, costing a clone on
	-- first launch.
	{
		"omacom/aether.nvim",
		branch = "v3",
		name = "aether",
		lazy = true,
		priority = 1000,
	},
}
