"use client"
import { useEffect, useState } from 'react'
import { LegacyKnowledgeList } from '@/components/knowledge/legacy-list'
import { AssetSearch } from '@/components/knowledge/asset-search'
import { KnowledgeWorkspace } from '@/components/knowledge/workspace'
/** XMZUPDATE 20261211 在现有知识库中分区展示原文档、正式资产和本人待审工作台。 */
export default function KnowledgePage(){const[tab,setTab]=useState('legacy');useEffect(()=>{const value=new URLSearchParams(window.location.search).get('tab');if(value==='assets'||value==='review')setTab(value)},[])
 /** XMZADD 20261211 保留当前分区在地址栏，便于详情和待审回执返回。 */
 function selectTab(value:string){setTab(value);const url=new URL(window.location.href);url.searchParams.set('tab',value);window.history.replaceState(null,'',url)}
 return <div className="space-y-6"><div><h1 className="text-lg font-semibold">知识库</h1><p className="mt-1 text-sm text-muted-foreground">项目知识、文档与经验统一管理；正式资产经过人工审核发布。</p></div><nav aria-label="知识库分区" className="flex gap-2 border-b border-border pb-3">{[['legacy','原有文档'],['assets','正式资产'],['review','待审工作台']].map(([key,label])=><button key={key} aria-current={tab===key?'page':undefined} onClick={()=>selectTab(key)} className={'rounded-md px-3 py-2 text-sm '+(tab===key?'bg-foreground text-background':'text-muted-foreground hover:bg-secondary')}>{label}</button>)}</nav>{tab==='legacy'?<LegacyKnowledgeList/>:tab==='assets'?<AssetSearch/>:<KnowledgeWorkspace/>}</div>
}
