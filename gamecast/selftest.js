var tv=new WebSocket('ws://localhost:8080/ws'),got=[];
tv.onopen=function(){tv.send(JSON.stringify({t:'tv'}));
 var p=new WebSocket('ws://localhost:8080/ws');
 p.onopen=function(){p.send(JSON.stringify({t:'join',name:'x'}));};
 p.onmessage=function(e){var m=JSON.parse(e.data);if(m.t==='welcome'){p.send(JSON.stringify({t:'in',k:'l',v:1}));p.send(JSON.stringify({t:'ping',ts:Date.now()}));}if(m.t==='pong')got.push('pong');};
};
tv.onmessage=function(e){got.push(JSON.parse(e.data).t);};
setTimeout(function(){console.log(got.join(','));process.exit(0)},800);
