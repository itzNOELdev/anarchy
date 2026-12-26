import {cubicOut} from 'svelte/easing';
import type {TransitionConfig} from 'svelte/transition';
import {prefersReducedMotion} from '$lib/utils/browser';

// How long dialogs and menus take to open and close, and the size they grow
// from, the same as in the shell and every Anarchy app.
const OPEN_DURATION = 100;
const CLOSE_DURATION = 80;
const CLOSED_SCALE = 0.98;

let off = false;

// Off with the desktop's own animations. The attribute turns the animations in
// app.css off.
export function setAnimationsOff(value: boolean) {
    off = value;
    document.documentElement.toggleAttribute('data-animations-off', value);
}

export function motionDuration(ms: number): number {
    return off || prefersReducedMotion() ? 0 : ms;
}

type Phase = {direction: 'in' | 'out'};

// What closes takes no more clicks, so it cannot be chosen from twice and does
// not cover what is under it.
function phase(node: Element, direction: Phase['direction']): number {
    const closing = direction === 'out';
    (node as HTMLElement).inert = closing;
    return motionDuration(closing ? CLOSE_DURATION : OPEN_DURATION);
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
            `scale: ${CLOSED_SCALE + (1 - CLOSED_SCALE) * t};` +
            (fade ? `opacity: ${t}` : ''),
    });
}
