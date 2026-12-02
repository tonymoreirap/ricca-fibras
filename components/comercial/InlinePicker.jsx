"use client";
import {useId,useState} from 'react';
import GrowthIcon from './GrowthIcon';
import x from './experience.module.css';
// Disclosure in document flow: no native select, dialog, portal or absolute positioning.
export default function InlinePicker({label,value,options,onChange,placeholder='Selecione',searchable=false,disabled=false,invalid=false}){
 const id=useId(),[open,O]=useState(false),[query,Q]=useState('');
 const picked=options.find(o=>o.value===value), visible=options.filter(o=>(o.label+' '+(o.detail||'')).toLocaleLowerCase('pt-BR').includes(query.toLocaleLowerCase('pt-BR')));
 return <div className={x.picker}><span id={id+'-label'} className={x.pickerLabel}>{label}</span><button type="button" className={x.pickerTrigger} aria-labelledby={id+'-label '+id+'-value'} aria-invalid={invalid||undefined} aria-expanded={open&&!disabled} aria-controls={id+'-options'} disabled={disabled||!options.length} onClick={()=>{O(!open);Q('')}}><span id={id+'-value'}>{picked?.label||placeholder}</span><GrowthIcon name="chevron" size={20}/></button>{open&&!disabled&&options.length>0&&<div id={id+'-options'} className={x.pickerOptions} role="group" aria-label={label}>{searchable&&<input className={x.pickerSearch} aria-label="Pesquisar opções" placeholder="Pesquisar opções" value={query} onChange={e=>Q(e.target.value)}/>}<div className={x.pickerList}>{visible.map(o=><button type="button" key={o.value} aria-pressed={o.value===value} className={x.pickerOption} onClick={()=>{onChange(o.value);O(false);Q('')}}><span><strong>{o.label}</strong>{o.detail&&<small>{o.detail}</small>}</span>{o.value===value&&<GrowthIcon name="check" size={18}/>}</button>)}{!visible.length&&<p>Nenhum resultado encontrado.</p>}</div></div>}</div>
}
