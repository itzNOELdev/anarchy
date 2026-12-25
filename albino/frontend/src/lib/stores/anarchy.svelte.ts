export interface AnarchyCapabilities {
    available: boolean;
    version: string;
    themesDir: string;
    stateDir: string;
    currentTheme: string;
    overrideApps: string[];
}

const EMPTY_CAPABILITIES: AnarchyCapabilities = {
    available: false,
    version: '',
    themesDir: '',
    stateDir: '',
    currentTheme: '',
    overrideApps: [],
};

let capabilities = $state<AnarchyCapabilities>({...EMPTY_CAPABILITIES});
let initialized = false;
let initialization: Promise<void> | null = null;

export function getAnarchyCapabilities(): AnarchyCapabilities {
    return capabilities;
}

export async function refreshAnarchyCapabilities(): Promise<void> {
    try {
        const {GetAnarchyCapabilities} = await import(
            '../../../bindings/albino/app'
        );
        const result = await GetAnarchyCapabilities();
        capabilities = {...result, overrideApps: result.overrideApps ?? []};
    } catch {
        capabilities = {...EMPTY_CAPABILITIES};
    }
    initialized = true;
}

export function initAnarchyCapabilities(): Promise<void> {
    if (initialized) return Promise.resolve();
    if (!initialization) {
        initialization = refreshAnarchyCapabilities().finally(() => {
            initialization = null;
        });
    }
    return initialization;
}
