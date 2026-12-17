import assert from 'node:assert/strict';
import {chromium} from 'playwright';
import {setup,enroll,call,owner} from './support.mjs';
import {mkdirSync} from 'node:fs';
const env=setup(),account=await enroll(env);
const root=await owner(env);
const creator=await enroll(env,{phone:env.ADMIN_PHONE,telegram_id:'12345'});
const link=await call(env,'/api/admin/link-installation',{token:root,method:'POST',body:{installation_token:creator.key}});
assert.equal(link.status,200);
const browser=await chromium.launch({channel:'chrome'});
mkdirSync('screens',{recursive:true});
try{
 for(const [name,width,height,colorScheme,reducedMotion] of [
  ['before',390,844,'dark','no-preference'],
  ['owner',390,844,'dark','no-preference'],
  ['dark',390,844,'dark','no-preference'],
  ['light',375,812,'light','no-preference'],
  ['compact',320,640,'dark','reduce'],
  ['tablet',1024,768,'light','reduce']]){
  const record=name==='owner';
  const page=await browser.newPage({viewport:{width,height},colorScheme,reducedMotion,...(record?{recordVideo:{dir:'screens',size:{width,height}}}:{})});
  page.setDefaultTimeout(5000);
  const errors=[];
  page.on('pageerror',e=>errors.push(String(e)));
  await page.exposeFunction('vaultCall',async body=>{
   const r=await call(env,'/api/v2/gifts',{token:record?creator.key:account.key,method:'POST',body});
   return Buffer.from(JSON.stringify(r.json)).toString('base64');
  });
  await page.addInitScript(()=>{window.webkit={messageHandlers:{vault:{
   async postMessage({seq,body}){window.reply(seq,await window.vaultCall(body));}
  }}};});
  const base=name==='before'?'../../before/':'../../';
  await page.goto(new URL(base+'migration/telegram-ios/Vault/index.html',import.meta.url).href);
  await page.evaluate(()=>window.start());
  const shot=async label=>{
   await page.waitForTimeout(540);
   await page.screenshot({path:'screens/'+name+'-'+label+'.png'});
   if(name==='dark'||name==='light'||record){
    const jpeg=await page.screenshot({type:'jpeg',quality:68});
    for(const chunk of jpeg.toString('base64').match(/.{1,2800}/g))console.log('EGSHOT:'+name+'-'+label+':'+chunk);
   }
   if(name!=='before')assert.ok(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth));
  };
  const click=a=>page.locator('[data-a="'+a+'"]').first().click();
  await page.locator('.card img').first().evaluate(img=>img.decode());
  await shot('shop');
  await click('show:49');
  await page.locator('.hero img').evaluate(img=>img.decode());
  await shot('gift');
  if(name!=='before'){
   if(record){
    const buttons=await page.locator('.actions button').evaluateAll(bs=>bs.map(b=>b.offsetHeight));
    assert.equal(buttons.length,2);
    assert.ok(buttons[0]===buttons[1]&&buttons[0]>=44);
    await page.waitForTimeout(1000);
   }
   await click('variant');
   await page.locator('.hero img').evaluate(img=>img.decode());
   assert.equal(await page.locator('.hero img').getAttribute('src'),'98.png');
   if(reducedMotion==='reduce')assert.equal(await page.evaluate(()=>document.getAnimations().length),0);
   if(record){
    await shot('imperial');
    await page.waitForTimeout(900);
    await click('mint');await click('accept');
    await page.locator('[data-a=wear]').waitFor();await click('wear');
    await page.locator('[data-a=remove]').waitFor();
    await shot('pinned');
    await click('back');
    await page.locator('#veil').waitFor({state:'hidden'});
    await click('tab:mine');await page.locator('.edition').first().waitFor();
    await shot('mine');assert.deepEqual(errors,[]);
    const movie=page.video();
    await page.close();
    await movie.saveAs('screens/EyeGram123-Vault.webm');
    await movie.delete();
    console.log('Gallery OK',name);
    continue;
   }
   await click('back');
   await page.locator('#veil').waitFor({state:'hidden'});
   await click('tab:sets');await click('set:0');await click('show:2');
   const h=await page.locator('.actions button').evaluateAll(bs=>bs.map(b=>b.offsetHeight));
   assert.ok(h.length===2&&h[0]===h[1]&&h[0]>=44);
   await page.keyboard.press('Escape');
   await page.locator('#veil').waitFor({state:'hidden'});
   await click('tab:mine');await click('devices');
   await page.locator('#pairCode').waitFor();
   assert.deepEqual(errors,[]);
  }
  console.log('Gallery OK',name);
  await page.close();
 }
}finally{await browser.close();}
