import { DatabaseSync } from 'node:sqlite'
import { join } from 'node:path'
import { spawn } from 'node:child_process'
import { mkdtempSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { randomBytes } from 'node:crypto'
import { once } from 'node:events'
import { setTimeout as delay } from 'node:timers/promises'

const home = mkdtempSync(join(tmpdir(), 'demo-tucano-'))
const token = process.env.DEMO_AUTH_TOKEN || randomBytes(24).toString('base64url')
const port = process.env.DEMO_PORT ?? '7337'
const env = { ...process.env, TUCANO_TOKEN: token, TUCANO_SEED: '1', TUCANO_FAKE_ENGINES: '1', TUCANO_DATA: home, TUCANO_LOCALE: process.env.DEMO_LANG ?? 'en-US', TUCANO_PORT: port, TUCANO_HOST: '127.0.0.1' }
const start = () => spawn(process.execPath, ['out/main/server.js'], { env, stdio: ['ignore', 'pipe', 'inherit'] })
async function ready(child) {
  for (let i=0;i<240 && child.exitCode === null;i++) {
    try { if((await fetch('http://127.0.0.1:'+port+'/',{headers:{cookie:'tucano='+token}})).status===200) return } catch {}
    await delay(250)
  }
  throw new Error('Server did not start.')
}
let child = start()
for (const event of ['SIGTERM','SIGINT']) process.on(event,()=>{child.kill();process.exit()})
await ready(child)
child.kill()
await once(child,'exit')
const db = new DatabaseSync(join(home,'tucano.db'))
db.prepare("UPDATE people SET name='Alex',named=1 WHERE role='owner'").run()
const save=db.prepare('INSERT OR REPLACE INTO settings (key, value) VALUES (?,?)')
for(const [key,value] of Object.entries({workspaceName:'Alex',viewMode:'completo',theme:'light',onboarding:{done:true}})) save.run(key,JSON.stringify(value))
const { id: owner } = db.prepare("SELECT id FROM people WHERE role = 'owner'").get()
const { id: lia } = db.prepare("SELECT id FROM agents WHERE handle='lia'").get()
const { id: theo } = db.prepare("SELECT id FROM agents WHERE handle='theo'").get()
const channels = db.prepare("SELECT id, name FROM conversations WHERE kind='channel' ORDER BY rowid").all()
const c = channels[0].id
const now = Date.now()
const info = { home, token, port, lia, theo, c, channels }
if(!process.env.DESKTOP) {
  db.prepare("UPDATE conversations SET name='planning' WHERE id=?").run(c)
  const say=(id,text,run,at)=>db.prepare("INSERT INTO messages (id,conversation_id,author_kind,author_id,text,at,run) VALUES (?,?,'agent',?,?,?,?)").run(id,c,lia,text,at,JSON.stringify({status:'done',steps:[],endedAt:at,...run}))
  if(process.env.DEMO_ARCHIVE) {
    say('m-archive','Should we retire the old test agent?',{proposals:[{id:'archive-demo',kind:'archive',agentIds:[theo],names:['Theo'],reason:'The old test cycle is complete.'}]},now-180000)
  }
  say('m-access','I need access to the issue tracker.',{approvalId:'permission',status:'waiting_approval'},now - 90000)
  db.prepare("INSERT INTO approvals (id,hash,agent_id,conversation_id,message_id,connector_id,connector_name,tool,args,why,high_risk,state,created_at,expires_at,requested_by) VALUES (?,?,?,?,?,?,?,?,?,?,0,'pending',?,?,?)").run('permission','demo-request',lia,c,'m-access','issues','Issues','request_access',JSON.stringify({level:'read_write',noReadOnly:true}),'Update the release checklist.',now-90000,now+3600000,owner)
  say('m-channel','Let’s keep the release review together.',{proposals:[{id:'channel-demo',kind:'channel',name:'release',members:[lia,theo],topic:'Review the next release',threads:true,reason:'Keep reviews in one place.'}]},now-60000)
}
db.close()
child=start()
await ready(child)
writeFileSync(process.argv[2], JSON.stringify(info),{mode:0o600})
console.log('Seeded test server ready.')
await once(child,'exit')
