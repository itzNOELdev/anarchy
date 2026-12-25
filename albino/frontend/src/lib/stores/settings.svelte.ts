import type {Settings} from '$lib/types/theme';

const defaults: Settings = {
    wallpaperFolder: '',
    includeZed: false,
    includeVscode: false,
    includeNeovim: false,
    selectedNeovimConfig: '',
    includedApps: {},
};

let settings = $state<Settings>({...defaults});

// Load saved settings on startup
loadSettings();

async function loadSettings() {
    try {
        const {GetSettings} = await import('../../../bindings/albino/app');
        const saved = await GetSettings();
        if (saved && typeof saved === 'object') {
            settings = {
                ...defaults,
                ...saved,
                includedApps: saved.includedApps ?? {},
            };
        }
    } catch {}
}

function persist() {
    import('../../../bindings/albino/app')
        .then(({SaveSettings}) => {
            SaveSettings(settings);
        })
        .catch(() => {});
}

export function getSettings(): Settings {
    return settings;
}

export function updateSettings(partial: Partial<Settings>): void {
    settings = {...settings, ...partial};
    persist();
}

export function setNeovimConfig(config: string): void {
    const includedApps = {...settings.includedApps};
    if (config) includedApps.neovim = true;
    else delete includedApps.neovim;
    updateSettings({
        selectedNeovimConfig: config,
        includeNeovim: !!config,
        includedApps,
    });
}
