window.BalanceAudio=(()=>{
 let ctx=null,enabled=true,prealert=true;
 function setup(opts={}){enabled=opts.sound!==false;prealert=opts.prealert!==false}\n async function unlock(){try{ctx=ctx||new(window.AudioContext||window.webkitAudioContext)();await ctx.resume()}catch{}}
 async function tone(freq=880,duration=.13,delay=0,volume=.18){if(!enabled)return;try{ctx=ctx||new(window.AudioContext||window.webkitAudioContext)();await ctx.resume();const o=ctx.createOscillator(),g=ctx.createGain(),t=ctx.currentTime+delay;o.type='sine';o.frequency.value=freq;g.gain.setValueAtTime(.0001,t);g.gain.exponentialRampToValueAtTime(volume,t+.015);g.gain.exponentialRampToValueAtTime(.0001,t+duration);o.connect(g).connect(ctx.destination);o.start(t);o.stop(t+duration+.02)}catch{}}
 function cue(type){if(type==='swirl'){tone(660,.12,0,.13);tone(880,.16,.17,.13)}else if(type==='finish'){tone(660,.2,0,.13);tone(830,.2,.2,.13);tone(990,.32,.4,.13)}else tone(880,.15)}
 function countdown(){if(prealert){tone(600,.08,0,.06);tone(600,.08,.2,.06);tone(600,.08,.4,.06)}}
 async function wake(){try{return await navigator.wakeLock?.request('screen')}catch{return null}}
 return {setup,unlock,cue,countdown,wake,test:()=>cue('finish')};
})();