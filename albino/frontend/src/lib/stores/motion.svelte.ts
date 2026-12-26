import {cubicOut} from 'svelte/easing';
import type {TransitionConfig} from 'svelte/transition';
import {prefersReducedMotion} from '$lib/utils/browser';

type Motion = {off: boolean; open: number; close: number; scale: number};

// How long dialogs and menus take to open and close, and the size they grow
// from, as the desktop sets it for the shell and every Anarchy app. Nothing
// moves until App.svelte has asked.
let motion: Motion = {off: false, open: 0, close: 0, scale: 1};

// The attribute turns the animations in app.css off with the desktop's own.
export function setMotion(value: Motion) {
    motion = value;
    document.documentElement.toggleAttribute('data-animations-off', value.off);
}

export function motionDuration(ms: number): number {
    return motion.off || prefersReducedMotion() ? 0 : ms;
}

type Phase = {direction: 'in' | 'out'};

// What closes takes no more clicks, so it cannot be chosen from twice and does
// not cover what is under it.
function phase(node: Element, direction: Phase['direction']): number {
    const closing = direction === 'out';
    (node as HTMLElement).inert = closing;
    return motionDuration(closing ? motion.close : motion.open);
}

// A dialog's scrim, with the dialog in it. As a function, so that each run
// knows its direction and reads the setting as it is then.
export function scrim(node: Element) {
    return ({direction}: Phase = {direction: 'in'}): TransitionConfig => ({
        duration: phase(node, direction),
        easing: cubicOut,
        css: t => `opacity: ${t}`,
    });
}

// A dialog, menu or popup: it fades and grows. `scale` is a property of its own
// here, so it adds to a transform that positions the element.
export function pop(node: Element, {fade = true}: {fade?: boolean} = {}) {
    return ({direction}: Phase = {direction: 'in'}): TransitionConfig => ({
        duration: phase(node, direction),
        easing: cubicOut,
        css: t =>
            `scale: ${motion.scale + (1 - motion.scale) * t};` +
            (fade ? `opacity: ${t}` : ''),
    });
}
