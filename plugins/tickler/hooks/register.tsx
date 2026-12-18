import { atom, read, update } from 'claude-code'
import type { EngineInterface, Register } from 'claude-code'

// `tickler statusline` prints "⏰ 2 (1 overdue)" for the repository of a folder, or nothing.
const segment = atom({ plugin: 'tickler', key: 'segment' } as const, '')

// A mod's process has no login shell PATH: try where Homebrew and `make install` put the CLI.
const candidates = ['/opt/homebrew/bin/tickler', '/usr/local/bin/tickler']
let binary: string | undefined

async function refresh($: EngineInterface) {
  const cwd = await $.session.cwd()
  const home = (await $.process.run(['/usr/bin/printenv', 'HOME']).catch(() => undefined))?.stdout.trim()
  const paths = binary ? [binary] : [...candidates, ...(home ? [`${home}/.local/bin/tickler`] : [])]
  for (const path of paths) {
    const ran = await $.process.run([path, 'statusline', '--cwd', cwd], { timeoutMs: 5000 }).catch(() => undefined)
    if (ran?.exitCode === 0) {
      binary = path
      await update($, segment, () => ran.stdout.trim())
      return
    }
  }
  await update($, segment, () => '')
}

export const register: Register = on => {
  on('session.start', async ($, e, next) => {
    const result = await next(e)
    await refresh($)
    $.clock.every(60_000, () => refresh($))
    return result
  })

  // The terminal has the status line (`tickler statusline`); this row is for Desktop and VS Code.
  on('ui.render', { component: 'AbovePrompt' }, async ($, e, next) => {
    const text = await read($, segment)
    if (e.surface === 'terminal' || text === '') {
      return next(e)
    }
    const { Box, Text } = $.ui.resolve(e)
    return (
      <Box>
        <Text dimColor>{text}</Text>
      </Box>
    )
  })
}
