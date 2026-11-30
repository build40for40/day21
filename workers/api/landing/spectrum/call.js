// A live briefing call with Mum, inside the landing page's phone.
// Spectrum.call(phone, {onEnd}) rings her through POST /calls with demo: true
// and joins the LiveKit room it returns. When she files the mission, the
// Worker checks it through POST /calls/tool and the phone shows the file.
(function(){
  var API="/day21/api/v1";
  var LIVEKIT="https://cdn.jsdelivr.net/npm/livekit-client@2.24.1/dist/livekit-client.umd.js";
  var LIVEKIT_SRI="sha384-GpoGEkJlx2sLomFuCCD/fOOaQojhrcwfW03ncXAYsWGWrC3G72awbt2c21WDrOvH";
  var TOOL_RPC="day21.tool",TOOL_INVALID=2422,TOOL_FAILED=2500;
  var DEMO_MS=4*60*1000,AGENT_WAIT_MS=20000;
  var UK="Europe/London";

  function esc(s){return String(s).replace(/[&<>"']/g,function(c){return"&#"+c.charCodeAt(0)+";"})}
  function fmt(opts){return new Intl.DateTimeFormat("en-GB",Object.assign({timeZone:UK},opts))}
  function ukTime(d){return fmt({hour:"2-digit",minute:"2-digit"}).format(d)}
  function ukDay(d){return new Intl.DateTimeFormat("en-CA",{timeZone:UK}).format(d)}
  function when(iso){
    var d=new Date(iso),day=ukDay(d);
    var label=day===ukDay(new Date())?"Today":day===ukDay(new Date(Date.now()+864e5))?"Tomorrow":fmt({weekday:"short"}).format(d);
    return label+" "+ukTime(d);
  }
  function localBeside(iso){
    var zone=Intl.DateTimeFormat().resolvedOptions().timeZone;
    if(!zone||zone===UK)return"";
    var d=new Date(iso),local=new Intl.DateTimeFormat("en-GB",{hour:"2-digit",minute:"2-digit"}).format(d);
    return local===ukTime(d)?"":local+" your time";
  }
  function titleCase(s){return s.toLowerCase().replace(/\b\w/g,function(c){return c.toUpperCase()})}
  function clock(ms){var s=Math.floor(ms/1000);return String(Math.floor(s/60)).padStart(2,"0")+":"+String(s%60).padStart(2,"0")}

  function installId(){
    var id;
    try{id=localStorage.getItem("day21.install")}catch(e){}
    if(id&&/^[A-Za-z0-9-]{16,64}$/.test(id))return id;
    id=crypto.randomUUID();
    try{localStorage.setItem("day21.install",id)}catch(e){}
    return id;
  }

  var loading;
  function loadLiveKit(){
    if(window.LivekitClient)return Promise.resolve(window.LivekitClient);
    return loading=loading||new Promise(function(ok,fail){
      var s=document.createElement("script");
      s.src=LIVEKIT;s.integrity=LIVEKIT_SRI;s.crossOrigin="anonymous";s.async=true;
      s.onload=function(){window.LivekitClient?ok(window.LivekitClient):fail(new Error("livekit"))};
      s.onerror=function(){loading=null;fail(new Error("livekit"))};
      document.head.appendChild(s);
    });
  }

  function post(path,body){
    return fetch(API+path,{method:"POST",headers:{"Content-Type":"application/json","X-Install-Id":installId()},body:JSON.stringify(body)})
      .then(function(res){return res.json().catch(function(){return{}}).then(function(out){out.status=res.status;out.ok=res.ok;return out})});
  }

  var MIC='<svg viewBox="0 0 24 24" width="18" height="18" aria-hidden="true"><rect x="9" y="3" width="6" height="12" rx="3" fill="currentColor"/><path d="M5 11a7 7 0 0 0 14 0M12 18v3" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"/></svg>';
  var MUTED='<svg viewBox="0 0 24 24" width="18" height="18" aria-hidden="true"><rect x="9" y="3" width="6" height="12" rx="3" fill="currentColor"/><path d="M5 11a7 7 0 0 0 14 0M12 18v3M4 4l16 16" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"/></svg>';

  function call(phone,opts){
    opts=opts||{};
    var LK,room,mic,startedAt,tick,agentWait,cap,finish,ended=false,muted=false,mission=null,agentState="",sawReadBack=false;
    var lines=[],byKey={},els={};

    function shell(body){
      phone.innerHTML='<div class="screen"><div class="island"></div><div class="status"><span>'+ukTime(new Date())+'</span><span>●●●</span></div><div class="body">'+body+'</div></div>';
      var q=function(sel){return phone.querySelector(sel)};
      return q;
    }

    function dialling(){
      var q=shell('<p class="mono center" style="margin-top:14px">Secure line</p>'+
        '<div class="ring-wrap" style="margin-top:34px">'+Spectrum.ring({kind:"call"},220)+'</div>'+
        '<p class="voice center" style="margin-top:28px" data-say>Putting you through to Mum.</p>'+
        '<p class="center muted" style="font-size:12.5px;margin-top:4px">Allow the mic, or type if you’d rather.</p>'+
        '<div class="grow"></div>'+
        '<button class="pill ghost" data-end>Hang up</button>');
      els.say=q("[data-say]");
      q("[data-end]").onclick=hangUp;
    }

    function onLine(){
      var q=shell('<div class="top"><div class="avatar" data-avatar>M</div><div class="who grow"><b>Mum</b><span data-sub>On the line</span></div><button class="end" data-end>End</button></div>'+
        '<div class="chat scroll grow" role="log" aria-live="polite" data-chat></div>'+
        '<p class="center muted hint" data-hint>'+(mic?"Talk, or type if you can’t.":"No mic, so it’s typing. Mum reads it all.")+'</p>'+
        '<form class="input" data-form><input class="field" data-text maxlength="400" autocomplete="off" placeholder="'+(mic?"Talk or type":"Type to Mum")+'" aria-label="Type to Mum">'+
        (mic?'<button type="button" class="mic-btn live" data-mic aria-label="Mute your mic" aria-pressed="false">'+MIC+'</button>':'<button class="mic-btn" aria-label="Send">›</button>')+
        '</form>');
      els.avatar=q("[data-avatar]");els.sub=q("[data-sub]");els.chat=q("[data-chat]");els.hint=q("[data-hint]");
      q("[data-end]").onclick=hangUp;
      q("[data-form]").onsubmit=function(e){
        e.preventDefault();
        var field=q("[data-text]"),text=field.value.trim();
        if(!text||!room)return;
        field.value="";
        add("typed-"+Date.now(),"you",text,false);
        room.localParticipant.sendText(text,{topic:"lk.chat"}).catch(function(){});
      };
      var micBtn=q("[data-mic]");
      if(micBtn)micBtn.onclick=function(){
        muted=!muted;
        (muted?mic.mute():mic.unmute()).catch(function(){});
        micBtn.innerHTML=muted?MUTED:MIC;
        micBtn.classList.toggle("live",!muted);
        micBtn.setAttribute("aria-pressed",String(muted));
        micBtn.setAttribute("aria-label",muted?"Unmute your mic":"Mute your mic");
      };
      lines.forEach(draw);
      status();
    }

    function status(){
      if(!els.sub)return;
      var doing={listening:"Listening",thinking:"Thinking",speaking:"Speaking"}[agentState]||"On the line";
      els.sub.textContent=(mission?"Filing the mission":doing)+" · "+clock(Date.now()-startedAt);
      els.avatar.classList.toggle("speaking",agentState==="speaking");
    }

    // Sound cues like [[click]] are played by the agent, never shown.
    function shown(text){return text.replace(/\[\[[a-z]+\]\]/g," ").replace(/\[(\[[a-z]*\]?)?$/,"").replace(/\s{2,}/g," ").trim()}

    function draw(line){
      if(!els.chat)return;
      if(!line.el){line.el=document.createElement("div");line.el.className="msg "+(line.who==="mum"?"mum voice":"you");els.chat.appendChild(line.el)}
      line.el.textContent=shown(line.text);
      els.chat.scrollTop=els.chat.scrollHeight;
    }

    function add(key,who,text,append){
      var line=byKey[key];
      if(!line){line=byKey[key]={who:who,text:""};lines.push(line)}
      line.text=append?line.text+text:text;
      if(shown(line.text))draw(line);
    }

    // Mum's lines grow chunk by chunk inside one stream. Their lines come as
    // a fresh stream per update of a segment, each with the whole text so far.
    function onTranscript(reader,from){
      var info=reader.info||{},attrs=info.attributes||{};
      var mine=from&&room&&room.localParticipant&&from.identity===room.localParticipant.identity;
      var key=(mine?"you:":"mum:")+(attrs["lk.segment_id"]||info.id);
      var first=true;
      (async function(){
        try{
          for await(var chunk of reader){add(key,mine?"you":"mum",chunk,!first);first=false}
        }catch(e){}
      })();
    }

    function agentIn(){
      if(!room)return null;
      var found=null;
      room.remoteParticipants.forEach(function(p){if(p.isAgent||(LK.ParticipantKind&&p.kind===LK.ParticipantKind.AGENT))found=p});
      return found;
    }

    function watchAgent(){
      var agent=agentIn();
      if(!agent)return;
      if(!els.chat&&!ended){clearTimeout(agentWait);onLine()}
      var state=(agent.attributes||{})["lk.agent.state"]||"";
      if(state===agentState)return;
      agentState=state;
      status();
      if(mission&&state==="speaking")sawReadBack=true;
      if(mission&&sawReadBack&&state!=="speaking")filed();
    }

    function onTool(data){
      var input;
      try{input=JSON.parse(data.payload).input}catch(e){return Promise.reject(new LK.RpcError(TOOL_FAILED,"The app couldn’t read that."))}
      return post("/calls/tool",{stage:"capture",now:new Date().toISOString(),input:input}).then(function(out){
        if(!out.ok)throw new LK.RpcError(out.error==="tool_invalid"?TOOL_INVALID:TOOL_FAILED,out.message||"The app couldn’t take that.");
        mission=out.event&&out.event.mission;
        status();
        // The read-back starts just after this answer. Hang up once she's said it.
        finish=setTimeout(function(){if(!sawReadBack)filed()},4000);
        cap=setTimeout(filed,45000);
        return"ok";
      },function(e){
        if(e instanceof LK.RpcError)throw e;
        throw new LK.RpcError(TOOL_FAILED,"The app couldn’t reach HQ.");
      });
    }

    function stop(){
      clearInterval(tick);clearTimeout(agentWait);clearTimeout(cap);clearTimeout(finish);
      var r=room;room=null;
      if(r)r.disconnect().catch(function(){});
      if(mic)mic.stop();
      phone.querySelectorAll("audio").forEach(function(a){a.remove()});
    }

    function filed(){
      if(ended)return;
      ended=true;stop();
      var m=mission,checks=(m.check_ins||[]);
      var rings=checks.length?checks.map(function(c){return ukTime(new Date(c.at))}).join(", ")+", then the closing call":"Just the closing call";
      var beside=localBeside(m.deadline);
      var first=checks[0];
      var q=shell('<p class="mono center" style="margin-top:22px">Mission file</p>'+
        '<h3 class="serif center file-title">'+esc(titleCase(m.title))+'</h3>'+
        '<dl class="rows">'+
          '<div><dt>Objective</dt><dd class="clamp">'+esc(m.goal)+'</dd></div>'+
          '<div><dt>Deadline</dt><dd>'+esc(when(m.deadline))+(beside?'<small>'+esc(beside)+'</small>':'')+'</dd></div>'+
          '<div><dt>Mum rings</dt><dd>'+esc(rings)+'</dd></div>'+
        '</dl>'+
        (first&&first.line?'<p class="voice muted clamp" style="margin-top:14px;font-size:15px">At '+esc(ukTime(new Date(first.at)))+': “'+esc(first.line)+'”</p>':'')+
        '<div class="grow"></div>'+
        '<p class="center muted" style="font-size:12px;margin-bottom:10px">That was a demo. With the app, she actually rings.</p>'+
        '<a class="pill" href="#get" data-get>Get the app</a>'+
        '<button class="pill ghost" style="margin-top:8px" data-back>Back to the tour</button>');
      q("[data-back]").onclick=function(){done()};
      q("[data-get]").onclick=function(){done()};
      if(opts.onState)opts.onState("filed");
    }

    function fail(message){
      if(ended)return;
      ended=true;stop();
      var q=shell('<p class="mono center" style="margin-top:14px">Secure line</p>'+
        '<div class="ring-wrap" style="margin-top:34px">'+Spectrum.ring({kind:"count",hours:0,text:"--:--",sub:"LINE CLOSED"},200)+'</div>'+
        '<p class="voice center" style="margin-top:24px">'+esc(message)+'</p>'+
        '<div class="grow"></div>'+
        '<button class="pill ghost" data-back>Back to the tour</button>');
      q("[data-back]").onclick=function(){done()};
      if(opts.onState)opts.onState("ended");
    }

    function done(){if(opts.onEnd)opts.onEnd()}

    function hangUp(){
      if(mission)return filed();
      if(ended)return;
      ended=true;stop();done();
    }

    function lost(){
      if(mission)return filed();
      fail(startedAt&&Date.now()-startedAt>DEMO_MS-10000?"That’s the demo’s four minutes. Get the app for the full briefing.":"The line dropped. Ring her back?");
    }

    async function start(){
      dialling();
      if(opts.onState)opts.onState("calling");
      try{LK=await loadLiveKit()}catch(e){return fail("Couldn’t load the call. Check your connection and try again.")}
      if(ended)return;
      room=new LK.Room({adaptiveStream:false,dynacast:false});
      room.startAudio().catch(function(){});
      try{mic=await LK.createLocalAudioTrack({echoCancellation:true,noiseSuppression:true,autoGainControl:true})}catch(e){mic=null}
      if(ended){if(mic)mic.stop();return}

      var ticket;
      try{ticket=await post("/calls",{handler:"mum",stage:"capture",now:new Date().toISOString(),demo:true})}
      catch(e){return fail("Couldn’t reach HQ. Try again in a minute.")}
      if(ended)return;
      if(ticket.status===503)return fail("Mum’s line is closed right now. The app still works.");
      if(!ticket.ok)return fail(ticket.message||"Mum’s line is busy. Try again in a minute.");

      var R=LK.RoomEvent;
      room.registerRpcMethod(TOOL_RPC,onTool);
      room.registerTextStreamHandler("lk.transcription",onTranscript);
      room.on(R.TrackSubscribed,function(track){
        if(track.kind!=="audio")return;
        var el=track.attach();el.hidden=true;phone.appendChild(el);
      });
      room.on(R.ParticipantConnected,watchAgent);
      room.on(R.ParticipantAttributesChanged,watchAgent);
      room.on(R.ParticipantDisconnected,function(p){
        if(!(p.isAgent||p.kind===LK.ParticipantKind.AGENT))return;
        lost();
      });
      room.on(R.AudioPlaybackStatusChanged,function(){
        if(room&&!room.canPlaybackAudio&&els.hint){
          els.hint.innerHTML='<button class="end" data-hear>Tap to hear Mum</button>';
          els.hint.querySelector("[data-hear]").onclick=function(){room.startAudio().then(function(){els.hint.textContent=mic?"Talk, or type if you can’t.":"Type to Mum."})};
        }
      });
      room.on(R.Disconnected,lost);

      startedAt=Date.now();
      try{await room.connect(ticket.server_url,ticket.participant_token)}
      catch(e){return fail("Couldn’t open the line. Try again in a minute.")}
      if(ended)return;
      if(mic)await room.localParticipant.publishTrack(mic).catch(function(){mic.stop();mic=null});
      if(els.say)els.say.textContent="Ringing Mum.";
      tick=setInterval(function(){
        status();
        if(Date.now()-startedAt>DEMO_MS&&!mission)fail("That’s the demo’s four minutes. Get the app for the full briefing.");
      },1000);
      agentWait=setTimeout(function(){if(!agentIn())fail("Mum didn’t pick up. Try again in a minute.")},AGENT_WAIT_MS);
      watchAgent();
    }

    start();
    return{hangUp:hangUp};
  }

  window.Spectrum=window.Spectrum||{};
  window.Spectrum.call=call;
})();
