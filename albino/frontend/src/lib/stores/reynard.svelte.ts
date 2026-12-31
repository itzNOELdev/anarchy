export interface ReynardCapabilities {
    available: boolean;
    version: string;
    themesDir: string;
    stateDir: string;
    currentTheme: string;
    overrideApps: string[];
}

const EMPTY_CAPABILITIES: ReynardCapabilities = {
    available: false,
    version: '',
    themesDir: '',
    stateDir: '',
    currentTheme: '',
    overrideApps: [],
};

let capabilities = $state<ReynardCapabilities>({...EMPTY_CAPABILITIES});
let initialized = false;
let initialization: Promise<void> | null = null;

export function getReynardCapabilities(): ReynardCapabilities {
    return capabilities;
}

export async function refreshReynardCapabilities(): Promise<void> {
    try {
        const {GetReynardCapabilities} = await import(
            '../../../bindings/albino/app'
        );
        const result = await GetReynardCapabilities();
        capabilities = {...result, overrideApps: result.overrideApps ?? []};
    } catch {
        capabilities = {...EMPTY_CAPABILITIES};
    }
    initialized = true;
}

export function initReynardCapabilities(): Promise<void> {
    if (initialized) return Promise.resolve();
    if (!initialization) {
        initialization = refreshReynardCapabilities().finally(() => {
            initialization = null;
        });
    }
    return initialization;
}
