.pragma library
function pad(n) {return String(n).padStart(2,"0");}
function day(d) {return d.getFullYear()+"-"+pad(d.getMonth()+1)+"-"+pad(d.getDate());}
function date(s) {return new Date(s+"T12:00:00");}
function add(d,n) {return new Date(d.getFullYear(),d.getMonth(),d.getDate()+n,12);}
function same(a,b) {return day(a)===day(b);}
function monthStart(d) {return new Date(d.getFullYear(),d.getMonth(),1,12);}
function weekStart(d,first) {return add(d,-((d.getDay()-first+7)%7));}
function cells(d,first) {const start=weekStart(monthStart(d),first),out=[];for(let i=0;i<42;i++)out.push(add(start,i));return out;}
function rows(d,first) {return Math.ceil(((monthStart(d).getDay()-first+7)%7+new Date(d.getFullYear(),d.getMonth()+1,0).getDate())/7);}
function hits(event,d) {const a=new Date(event.occurrence),b=new Date(event.finish),x=new Date(d.getFullYear(),d.getMonth(),d.getDate()),y=new Date(d.getFullYear(),d.getMonth(),d.getDate()+1);return a<y&&b>x;}
function title(d,view,locale) {
 if(view==="year")return String(d.getFullYear());
 if(view==="day")return d.toLocaleDateString(locale,"dddd d 'de' MMMM yyyy");
 return d.toLocaleDateString(locale,"MMMM yyyy");
}
function clock(hour,minute) {return (hour%12||12)+":"+pad(minute)+" "+(hour<12?"AM":"PM");}
function time(s) {const t=s.substring(11,16).split(":");return clock(Number(t[0]),Number(t[1]));}
function isoTime(value) {
 const match=String(value).trim().match(/^(1[0-2]|[1-9]):([0-5][0-9])\s*(AM|PM)$/i);
 if(!match)return "";
 return pad(Number(match[1])%12+(match[3].toUpperCase()==="PM"?12:0))+":"+match[2];
}
function lanes(list) {
 const sorted=list.slice().sort((a,b)=>a.y-b.y||b.h-a.h),clusters=[];let group=[],end=-1;
 for(const e of sorted){if(e.y>=end&&group.length){clusters.push(group);group=[];end=-1;}group.push(e);end=Math.max(end,e.y+e.h);}
 if(group.length)clusters.push(group);
 const result=[];
 for(const g of clusters){const ends=[];for(const e of g){let col=ends.findIndex(v=>v<=e.y);if(col<0)col=ends.length;ends[col]=e.y+e.h;e.col=col;}for(const e of g){e.cols=ends.length;result.push(e);}}
 return result;
}
function displayDate(iso) {if(!iso)return "";const p=iso.split("-");return p.length===3?p[2]+"/"+p[1]+"/"+p[0]:iso;}
function isoDate(value) {const p=String(value).match(/^(\d{1,2})\/(\d{1,2})\/(\d{4})$/);return p?p[3]+"-"+pad(Number(p[2]))+"-"+pad(Number(p[1])):"";}
function isBand(event) {
 if(event.all_day)return true;
 return day(new Date(event.occurrence))!==day(new Date(new Date(event.finish).getTime()-1));
}
function dayOffset(a,b) {return Math.round((Date.UTC(a.getFullYear(),a.getMonth(),a.getDate())-Date.UTC(b.getFullYear(),b.getMonth(),b.getDate()))/86400000);}
function monthBands(events,start,weeks) {
 const bars=[],counts=[];
 for(let w=0;w<weeks;w++) {
  const week=add(start,w*7),list=[];
  for(const event of events) {
   if(!isBand(event))continue;
   const a=new Date(event.occurrence),b=new Date(new Date(event.finish).getTime()-1);
   const left=dayOffset(a,week),right=dayOffset(b,week)+1;
   if(left>=7||right<=0)continue;
   list.push({event:event,week:w,start:Math.max(0,left),span:Math.min(7,right)-Math.max(0,left),before:left<0,after:right>7});
  }
  list.sort((a,b)=>a.start-b.start||b.span-a.span||a.event.title.localeCompare(b.event.title));
  const ends=[];
  for(const band of list){let lane=ends.findIndex(end=>end<=band.start);if(lane<0)lane=ends.length;ends[lane]=band.start+band.span;band.lane=lane;bars.push(band);}
  counts.push(ends.length);
 }
 return {bars:bars,counts:counts};
}
