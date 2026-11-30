// Spectrum app screens: one made up mission, from brief to report.
// window.Spectrum.screens is the list; Spectrum.render(el, i) draws one into a .phone.
(function(){
  var INK="#F1EEE7",BRASS="#C9A55C",R=112,C=2*Math.PI*R;
  var MONO='font-family="IBM Plex Mono,ui-monospace,monospace"',SERIF='font-family="Newsreader,Georgia,serif"';

  // The bezel: 60 ticks, a brass marker at 12 for the latest time to start, and
  // a brass arc for the hours left before it. The full ring is 12 hours.
  function ring(s,size){
    var o='<svg class="ring" width="'+size+'" height="'+size+'" viewBox="-10 -10 320 320" aria-hidden="true">';
    for(var i=0;i<60;i++){
      var a=(i*6-90)*Math.PI/180,big=i%5===0,r1=big?130:135;
      o+='<line x1="'+(150+r1*Math.cos(a)).toFixed(1)+'" y1="'+(150+r1*Math.sin(a)).toFixed(1)+'" x2="'+(150+142*Math.cos(a)).toFixed(1)+'" y2="'+(150+142*Math.sin(a)).toFixed(1)+'" stroke="#8FB0D6" stroke-opacity="'+(big?.7:.35)+'" stroke-width="'+(big?2:1)+'"/>';
    }
    o+='<path d="M143 -6 L157 -6 L150 6 Z" fill="'+BRASS+'"/>';
    if(s.kind==="call")o+='<circle class="pulse" cx="150" cy="150" r="'+R+'" fill="none" stroke="'+BRASS+'" stroke-width="2"/><circle class="pulse two" cx="150" cy="150" r="'+R+'" fill="none" stroke="'+BRASS+'" stroke-width="2"/>';
    o+='<circle cx="150" cy="150" r="'+R+'" fill="none" stroke="#8FB0D6" stroke-opacity=".18" stroke-width="3.5"/>';
    if(s.kind==="count"){
      var f=Math.max(0,Math.min(1,s.hours/12));
      o+='<circle cx="150" cy="150" r="'+R+'" fill="none" stroke="'+BRASS+'" stroke-width="3.5" stroke-linecap="round" stroke-dasharray="'+(f*C).toFixed(1)+' '+C.toFixed(1)+'" transform="rotate('+(-90-f*360)+' 150 150)"/>';
      o+='<text x="150" y="160" text-anchor="middle" '+MONO+' font-size="'+(s.big||44)+'" font-weight="500" letter-spacing="-1" fill="'+INK+'">'+s.text+'</text>';
      o+='<text x="150" y="192" text-anchor="middle" '+MONO+' font-size="13" letter-spacing="2" fill="'+BRASS+'">'+(s.sub||"TO GO")+'</text>';
    }
    if(s.kind==="call"||s.kind==="done"||s.kind==="live")o+='<circle cx="150" cy="150" r="'+R+'" fill="none" stroke="'+BRASS+'" stroke-width="3.5"/>';
    if(s.kind==="call"){
      o+='<text x="150" y="162" text-anchor="middle" '+SERIF+' font-size="54" font-weight="500" fill="'+INK+'">Mum</text>';
      o+='<text x="150" y="194" text-anchor="middle" '+MONO+' font-size="13" letter-spacing="2" fill="'+BRASS+'">CALLING</text>';
    }
    if(s.kind==="live"){
      o+='<text x="150" y="160" text-anchor="middle" '+MONO+' font-size="44" font-weight="500" fill="'+INK+'">'+s.text+'</text>';
      o+='<text x="150" y="192" text-anchor="middle" '+MONO+' font-size="13" letter-spacing="2" fill="'+BRASS+'">ON THE LINE</text>';
    }
    if(s.kind==="done")o+='<path d="M122 152 L143 172 L180 130" fill="none" stroke="'+BRASS+'" stroke-width="6" stroke-linecap="round" stroke-linejoin="round"/>';
    return o+'</svg>';
  }

  // The input bar on every conversation screen: type in the field, or tap the brass mic to talk.
  function input(ph,live){return '<div class="input"><span class="field">'+ph+'</span><span class="mic-btn'+(live?' live':'')+'"><svg viewBox="0 0 24 24" width="18" height="18" aria-hidden="true"><rect x="9" y="3" width="6" height="12" rx="3" fill="currentColor"/><path d="M5 11a7 7 0 0 0 14 0M12 18v3" stroke="currentColor" stroke-width="2" fill="none" stroke-linecap="round"/></svg></span></div>'}
  function top(sub){return '<div class="top"><div class="avatar">M</div><div class="who"><b>Mum</b><span>'+sub+'</span></div></div>'}

  var screens=[
    {id:"brief",time:"09:10",title:"You brief Mum",caption:"Talk or type, like a voice note. What, when, how long.",
     html:top("Secure line · listening")+
      '<div class="chat grow">'+
        '<div class="msg mum voice">Morning, Agent. What can’t we miss today?</div>'+
        '<div class="msg you">Cancel the dog food subscription before it renews tomorrow at nine. Ten minutes, I need my login.</div>'+
        '<div class="msg mum voice">And if it renews?</div>'+
        '<div class="msg you">Another £38 of kibble.</div>'+
      '</div>'+
      '<p class="center muted" style="font-size:12px;margin-bottom:8px">Talk or type. Mum hears both.</p>'+input("Listening\u2026",true)},

    {id:"file",time:"09:11",title:"Your mission file",caption:"A codename for your task, a deadline, and the latest time to start.",
     html:'<p class="mono center" style="margin-top:28px">Mission file</p>'+
      '<h3 class="serif center" style="font-size:38px;line-height:1.05;margin:10px 0 0">Silent<br>Kibble</h3>'+
      '<dl class="rows">'+
        '<div><dt>Objective</dt><dd>Cancel the dog food subscription</dd></div>'+
        '<div><dt>Deadline</dt><dd>Tomorrow 09:00</dd></div>'+
        '<div><dt>Start by</dt><dd class="mono" style="font-size:13px">21:00</dd></div>'+
        '<div><dt>Could trip you up</dt><dd>The “pause instead?” button</dd></div>'+
      '</dl>'+
      '<p class="voice muted grow" style="margin-top:16px;font-size:15px">“They’ll offer you a pause. Decline it politely.”</p>'+
      '<div class="pill">Start mission</div>'},

    {id:"mission",time:"09:40",title:"Mum checks in",caption:"One ring, one number, one task. You pick your slot.",
     html:'<p class="mono center" style="margin-top:14px">Silent Kibble</p>'+
      '<div class="ring-wrap" style="margin-top:22px">'+ring({kind:"count",hours:11.33,text:"11h 20m",big:40},220)+'</div>'+
      '<p class="center serif" style="font-size:26px;line-height:1.1;margin-top:16px">Cancel the dog food subscription</p>'+
      '<p class="center muted">Start by 21:00</p>'+
      '<div class="grow"></div>'+
      '<span class="chip">Your slot: 19:30 · in your calendar</span>'+
      '<div class="actions"><span>Done</span><b>Call Mum</b><span>Stand down</span></div>'},

    {id:"nudge",time:"20:15",title:"Mum reminds you",caption:"Shorter as time runs out. Never angrier.",
     html:'<p class="lock-time">20:15</p><p class="lock-date">Monday 30 November</p>'+
      '<div class="notif"><div class="head"><b>Mum · SILENT KIBBLE</b><span>now</span></div>'+
      '<p class="voice" style="font-size:15.5px">Last clean shot before nine. Dog food.</p></div>'+
      '<p class="center muted" style="font-size:12px">The dishwasher needed emptying. Obviously.</p>'},

    {id:"call",time:"21:00",title:"Mum calls",caption:"At your latest time to start, she rings. Full screen, like a real call.",
     html:'<p class="mono center" style="margin-top:14px">Secure line</p>'+
      '<div class="ring-wrap" style="margin-top:34px">'+ring({kind:"call"},220)+'</div>'+
      '<p class="voice center" style="margin-top:28px">“Agent. Pick up. This is the one.”</p>'+
      '<p class="center muted" style="font-size:12.5px;margin-top:4px">Silent Kibble · cancel the dog food subscription</p>'+
      '<div class="grow"></div>'+
      '<div class="call-btns"><div class="no"><i></i>Later</div><div class="yes"><i></i>Answer</div></div>'},

    {id:"live",time:"21:01",title:"She stays on the line",caption:"Step by step, until it’s done. Talk back, or type if you can’t.",
     html:top("On the line · 02:14")+
      '<div class="chat grow">'+
        '<div class="msg mum voice">Laptop open. Account, then subscriptions.</div>'+
        '<div class="msg you">It’s asking if I want to pause instead.</div>'+
        '<div class="msg mum voice">The trap. Decline it politely and hit cancel.</div>'+
        '<div class="msg you">Done. Email’s here.</div>'+
      '</div>'+
      input("Talk or type",true)},

    {id:"report",time:"21:04",title:"Mission complete",caption:"The ring closes. No streaks, no shame. Brief the next one.",
     html:'<p class="mono center" style="margin-top:14px">Mission report</p>'+
      '<div class="ring-wrap" style="margin-top:26px">'+ring({kind:"done"},190)+'</div>'+
      '<h3 class="serif center" style="font-size:30px;margin:22px 0 0">Silent Kibble</h3>'+
      '<p class="center muted">Done at 21:04 · 12 hours to spare</p>'+
      '<p class="voice center" style="margin-top:16px">“Clean work, Agent. Mum out.”</p>'+
      '<div class="grow"></div>'+
      '<div class="pill ghost">Brief the next one</div>'}
  ];

  var STATUS={brief:"09:10",file:"09:11",mission:"09:40",nudge:"",call:"21:00",live:"21:01",report:"21:04"};
  function render(phone,i){
    var s=screens[i];
    phone.innerHTML='<div class="screen s-'+s.id+'"><div class="island"></div><div class="status"><span>'+(STATUS[s.id]||"")+'</span><span>●●●</span></div><div class="body">'+s.html+'</div></div>';
  }
  window.Spectrum={screens:screens,render:render,ring:ring};
})();
