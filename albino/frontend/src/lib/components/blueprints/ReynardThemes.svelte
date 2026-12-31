<script lang="ts">
    import {onMount} from 'svelte';
    import {showToast} from '$lib/stores/ui.svelte';
    import {
        getCachedThumbnail,
        loadThumbnail,
    } from '$lib/stores/imagecache.svelte';
    import type * as reynard from '../../../../bindings/albino/internal/reynard/models';
    import EmptyState from '$lib/components/shared/EmptyState.svelte';
    import SearchIcon from '$lib/components/shared/SearchIcon.svelte';
    import ThemeCard from './ThemeCard.svelte';
    import ThemeCardSkeleton from './ThemeCardSkeleton.svelte';
    import {
        LIBRARY_CARD_MIN_WIDTH,
        getLibraryCardSize,
    } from '$lib/stores/cardsize.svelte';
    import {
        getReynardCapabilities,
        refreshReynardCapabilities,
    } from '$lib/stores/reynard.svelte';
    import {
        filterByQuery,
        getLibraryQuery,
        setLibraryQuery,
        getSystemThemes,
        getSystemThemesLoading,
        loadSystemThemes,
    } from '$lib/stores/library.svelte';
    import {clearActive} from '$lib/stores/activeTheme.svelte';
    import {loadSystemThemeIntoEditor} from '$lib/actions/importActions';

    type Theme = reynard.Theme;

    let allThemes = $derived(getSystemThemes());
    let themes = $derived(filterByQuery(allThemes, titleOf));
    let query = $derived(getLibraryQuery());
    let isLoading = $derived(getSystemThemesLoading());
    let applyingName = $state('');
    let capabilities = $derived(getReynardCapabilities());

    onMount(() => {
        loadSystemThemes();
    });

    $effect(() => {
        for (const theme of themes) {
            const preview = theme.preview || theme.wallpapers?.[0];
            if (preview) loadThumbnail(preview);
        }
    });

    function slugOf(name: string): string {
        return (
            name
                .toLowerCase()
                .replace(/[^a-z0-9]+/g, '-')
                .replace(/^-+|-+$/g, '') || 'theme'
        );
    }

    // A theme with both halves has a card for each.
    function titleOf(theme: Theme): string {
        return theme.half ? `${theme.name} (${theme.half})` : theme.name;
    }

    async function handleApply(theme: Theme) {
        if (applyingName || !theme.canApply) return;
        applyingName = titleOf(theme);
        try {
            const {ApplyReynardThemeByName} = await import(
                '../../../../bindings/albino/app'
            );
            await ApplyReynardThemeByName(theme.name, theme.half);
            clearActive();
            await refreshReynardCapabilities();
            await loadSystemThemes();
            showToast(`Applied theme: ${titleOf(theme)}`);
        } catch (error: unknown) {
            const message =
                typeof error === 'string'
                    ? error
                    : error instanceof Error
                      ? error.message
                      : 'Failed to apply theme';
            showToast(message);
        } finally {
            applyingName = '';
        }
    }
</script>

{#snippet tag(label: string)}
    <span
        class="border-border text-fg-secondary whitespace-nowrap border px-1.5 py-0.5 text-[10.5px]"
        >{label}</span
    >
{/snippet}

{#if isLoading}
    <div
        class="grid gap-4"
        style:grid-template-columns="repeat(auto-fill, minmax({LIBRARY_CARD_MIN_WIDTH[
            getLibraryCardSize()
        ]}px, 1fr))"
    >
        {#each Array(8) as _, i (i)}
            <ThemeCardSkeleton />
        {/each}
    </div>
{:else if allThemes.length > 0 && themes.length === 0}
    <EmptyState
        title={`No themes match "${query.trim()}"`}
        actionLabel="Clear"
        onaction={() => setLibraryQuery('')}
    >
        {#snippet icon()}
            <SearchIcon size="h-[26px] w-[26px]" strokeWidth={1.5} />
        {/snippet}
    </EmptyState>
{:else if themes.length === 0}
    <EmptyState
        title="No system themes found"
        body={capabilities.themesDir || 'Install a theme with Reynard.'}
    >
        {#snippet icon()}
            <svg
                class="h-6 w-6"
                viewBox="0 0 24 24"
                fill="none"
                stroke="currentColor"
                stroke-width="1.5"
                stroke-linecap="round"
                stroke-linejoin="round"
            >
                <path d="M18.37 2.63a2.12 2.12 0 0 1 3 3L14 13l-4 1 1-4z"
                ></path>
                <path
                    d="M9 14.5A3.5 3.5 0 0 0 5.5 18c-1.2 0-2.5.7-2.5 2 2 0 4.5-1 5.5-3.5"
                ></path>
            </svg>
        {/snippet}
    </EmptyState>
{:else}
    <div
        class="grid gap-4"
        style:grid-template-columns="repeat(auto-fill, minmax({LIBRARY_CARD_MIN_WIDTH[
            getLibraryCardSize()
        ]}px, 1fr))"
    >
        {#each themes as theme, i (titleOf(theme) + '_' + i)}
            {@const preview = theme.preview || theme.wallpapers?.[0]}
            <ThemeCard
                name={titleOf(theme)}
                colors={theme.colors || []}
                thumbnail={preview ? getCachedThumbnail(preview) || '' : ''}
                slug={slugOf(titleOf(theme))}
                meta="Reynard · installed"
                active={!!theme.isCurrentTheme}
                editTitle="Open its colors in the editor"
                onedit={() => loadSystemThemeIntoEditor(theme)}
                applyLabel={applyingName === titleOf(theme)
                    ? 'Applying...'
                    : 'Apply'}
                applyDisabled={!!applyingName || !theme.canApply}
                applyTitle={theme.canApply
                    ? 'Apply with Reynard'
                    : 'This theme is available for editing only'}
                onapply={() => handleApply(theme)}
            >
                {#snippet tags()}
                    {#if theme.isOverlay}
                        {@render tag('Overlay')}
                    {/if}
                    {#if theme.isAlbinoGenerated}
                        {@render tag('Albino')}
                    {/if}
                {/snippet}
            </ThemeCard>
        {/each}
    </div>
{/if}
