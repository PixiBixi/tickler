export type Segment = string

declare module 'claude-code' {
  interface PluginState {
    tickler: { segment: Segment }
  }
}
