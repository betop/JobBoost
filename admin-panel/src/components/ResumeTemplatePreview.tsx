"use client";

import { useEffect, useRef, useState } from "react";
import { Loader2 } from "lucide-react";
import { renderResumePreviewUrl } from "@/utils/pdfDownload";
import { clampItemCount, type ItemCounts, type ResumeSections } from "@/utils/resumeSections";

/**
 * Live PDF preview of the selected template with "John Doe" sample data, rendered by the same
 * swiftcv generator the extension uses. Section/item checkboxes and bullet counts are applied to the
 * sample the same way the server applies them to a generated resume (apply_section_preferences).
 * Item counts set how many sample projects / certifications / leadership entries are shown.
 */

const BULLETS = [
  "Built an event-driven order pipeline on AWS Lambda and SQS, cutting checkout latency 38% for 2M monthly users.",
  "Led migration of 40 REST services to GraphQL federation, reducing client payload size 45%.",
  "Introduced contract testing with Pact across 12 teams, lowering integration defects 30%.",
  "Optimized PostgreSQL queries and indexes, trimming p95 API response time from 420ms to 180ms.",
  "Mentored 4 engineers through code reviews and pairing, raising sprint throughput 20%.",
  "Automated blue-green deployments with Terraform and GitHub Actions, enabling 15 releases per week.",
  "Designed a feature-flag service adopted by 9 product squads, shortening rollout cycles 50%.",
  "Instrumented services with OpenTelemetry, reducing mean time to resolution 35%.",
  "Partnered with product and design to ship a one-click reorder flow, lifting repeat purchases 12%.",
  "Hardened authentication with OAuth 2.0 and short-lived tokens, closing 14 audit findings.",
];

type Rec = Record<string, unknown>;

// Sample pools (10 each = the max item count). "Auto" shows the first item only.
const CERTIFICATIONS: Rec[] = [
  { name: "AWS Certified Developer - Associate", issuer: "Amazon Web Services", date: "Jun 2024", url: "https://www.credly.com/badges/example" },
  { name: "Certified Kubernetes Application Developer", issuer: "The Linux Foundation", date: "Mar 2024" },
  { name: "HashiCorp Certified: Terraform Associate", issuer: "HashiCorp", date: "Nov 2023" },
  { name: "Google Professional Cloud Developer", issuer: "Google Cloud", date: "Aug 2023" },
  { name: "Microsoft Certified: Azure Developer Associate", issuer: "Microsoft", date: "May 2023" },
  { name: "MongoDB Certified Developer Associate", issuer: "MongoDB", date: "Jan 2023" },
  { name: "CompTIA Security+", issuer: "CompTIA", date: "Oct 2022" },
  { name: "Oracle Certified Professional: Java SE 17 Developer", issuer: "Oracle", date: "Jul 2022" },
  { name: "Certified ScrumMaster", issuer: "Scrum Alliance", date: "Apr 2022" },
  { name: "GitHub Actions Certification", issuer: "GitHub", date: "Feb 2022" },
];

const PROJECTS: Rec[] = [
  { name: "Inventory Forecasting Service (Python, FastAPI)", description: "Developed a demand forecasting API that reduced stockouts 22% across 300 SKUs." },
  { name: "Realtime Order Tracker (TypeScript, WebSockets)", description: "Built a live order-status dashboard serving 5K concurrent users with sub-second updates." },
  { name: "Price Comparison Crawler (Go, Redis)", description: "Wrote a concurrent crawler indexing 1M product prices daily with 99.5% freshness." },
  { name: "Feature Flag CLI (Node.js)", description: "Created a CLI to audit stale flags, removing 120 dead code paths across 9 repos." },
  { name: "Recommendation Engine (Python, PyTorch)", description: "Trained a collaborative-filtering model that lifted click-through 9% in A/B tests." },
  { name: "Log Anomaly Detector (Rust)", description: "Implemented streaming anomaly detection over 2 GB/hour of logs with 40 MB memory." },
  { name: "Serverless Image Resizer (AWS Lambda, S3)", description: "Shipped on-the-fly image resizing that cut page weight 35% for mobile shoppers." },
  { name: "Open-Source Rate Limiter (Go)", description: "Published a token-bucket library adopted by 30+ projects, 800 GitHub stars." },
  { name: "Checkout Load Test Suite (k6)", description: "Designed load tests simulating Black Friday traffic, exposing 3 scaling bottlenecks." },
  { name: "Accessibility Linter (TypeScript)", description: "Built an ESLint plugin flagging 25 WCAG issues, adopted by 4 frontend teams." },
];

const LEADERSHIP: Rec[] = [
  { name: "Platform Reliability Guild", role: "Organizer", description: "Organized a cross-team guild that standardized on-call runbooks for 6 services." },
  { name: "Engineering Mentorship Program", role: "Mentor", description: "Mentored 6 junior engineers; 4 were promoted within 18 months." },
  { name: "Internal Tech Talks Series", role: "Coordinator", description: "Ran a monthly talk series with 25 sessions and 80 average attendees." },
  { name: "Hackathon Team", role: "Team Captain", description: "Led a 4-person team to first place with a fraud-detection prototype later productized." },
  { name: "Campus Recruiting", role: "Interviewer", description: "Conducted 60+ technical interviews and redesigned the take-home exercise." },
  { name: "Open-Source Maintainer", role: "Maintainer", description: "Triaged 300+ issues and reviewed 150 pull requests for a popular API toolkit." },
  { name: "Women in Tech Meetup", role: "Volunteer", description: "Co-hosted quarterly meetups growing membership from 40 to 220." },
  { name: "Code Quality Initiative", role: "Driver", description: "Introduced static analysis gates that cut production bugs 25% in two quarters." },
  { name: "Freelance Web Studio", role: "Founder", description: "Delivered 12 client websites and grew repeat business to 60% of revenue." },
  { name: "University ACM Chapter", role: "Vice President", description: "Organized coding workshops for 150 students and a regional programming contest." },
];

const SAMPLE = {
  header: {
    name: "JOHN DOE",
    title: "Senior Software Engineer",
    location: "Austin, TX",
    email: "john.doe@example.com",
    phone: "(555) 123-4567",
    linkedin: { display: "in/johndoe", url: "https://www.linkedin.com/in/johndoe" },
    github: { display: "github.com/johndoe", url: "https://github.com/johndoe" },
  },
  summary:
    "Software engineer with 4+ years building scalable cloud services and APIs for e-commerce platforms, focused on performance, reliability and developer productivity.",
  career_breakdowns: [
    { company: "Acme Commerce", title: "Senior Software Engineer", date_range: "Jan 2024 - Present", location: "Austin, TX", bullets: BULLETS, kind: "current" },
    { company: "Globex Systems", title: "Software Engineer", date_range: "Sep 2022 - Dec 2023", location: "Remote", bullets: [...BULLETS].reverse(), kind: "former" },
    { company: "Initech", title: "Software Engineering Intern", date_range: "May 2022 - Aug 2022", location: "Dallas, TX", bullets: BULLETS.slice(2), kind: "internship" },
  ],
  education: [
    {
      institution: "University of Texas at Austin",
      degree: "BACHELOR OF SCIENCE",
      major: "Computer Science",
      location: "Austin, TX",
      year: "May 2022",
      highlights: "Dean's List, ACM Chapter Officer",
      Relevant: "Distributed Systems, Databases, Algorithms",
    },
  ],
  certifications: [] as Rec[],
  portfolio_projects: [] as Rec[],
  leadership_enterpreneurial_experience: [] as Rec[],
  technical_skills: {
    programming: "TypeScript, Python, Go, SQL",
    softwares: "AWS, Terraform, Docker, Kubernetes, PostgreSQL",
    project_management: "Agile, Scrum, Jira",
  },
  languages: ["English (Native)", "Spanish (Professional)"],
};

/** Item count for the preview: 0 / missing = "Auto", shown as one sample item */
const previewCount = (v: unknown) => clampItemCount(v) || 1;

function applySections(s: ResumeSections, counts?: Partial<ItemCounts>): Rec {
  const r: Rec = JSON.parse(JSON.stringify(SAMPLE));
  r.certifications = CERTIFICATIONS.slice(0, previewCount(counts?.certifications_count));
  r.portfolio_projects = PROJECTS.slice(0, previewCount(counts?.key_projects_count));
  r.leadership_enterpreneurial_experience = LEADERSHIP.slice(0, previewCount(counts?.leadership_count));
  const header = r.header as Rec;
  const headerMap: [keyof ResumeSections, string][] = [
    ["name", "name"], ["headline", "title"], ["location", "location"], ["email", "email"],
    ["phone", "phone"], ["linkedin", "linkedin"], ["github", "github"],
  ];
  headerMap.forEach(([pref, key]) => { if (!s[pref]) delete header[key]; });
  // The generator needs a name or summary to render; keep a placeholder name if both are hidden
  if (!header.name && !s.summary) header.name = " ";
  if (!s.summary) delete r.summary;

  if (!s.work_experience) {
    delete r.career_breakdowns;
  } else {
    r.career_breakdowns = (r.career_breakdowns as Rec[]).map((job) => {
      const j = { ...job };
      const limit = j.kind === "current" ? s.bullets_current : j.kind === "internship" ? s.bullets_internship : s.bullets_former;
      j.bullets = (j.bullets as string[]).slice(0, limit);
      delete j.kind;
      if (!s.work_position_title) delete j.title;
      if (!s.work_company_name) delete j.company;
      if (!s.work_location) delete j.location;
      if (!s.work_date) delete j.date_range;
      if (!s.work_bullets) delete j.bullets;
      return j;
    });
  }

  if (!s.education) {
    delete r.education;
  } else {
    r.education = (r.education as Rec[]).map((e) => {
      const x = { ...e };
      if (!s.edu_university_name) delete x.institution;
      if (!s.edu_degree) delete x.degree;
      if (!s.edu_field_of_study) delete x.major;
      if (!s.edu_location) delete x.location;
      if (!s.edu_date) delete x.year;
      if (!s.edu_highlights) delete x.highlights;
      if (!s.edu_relevant_coursework) delete x.Relevant;
      return x;
    });
  }

  if (!s.certifications) {
    delete r.certifications;
  } else {
    r.certifications = (r.certifications as Rec[]).map((c) => {
      const x = { ...c };
      if (!s.cert_name) delete x.name;
      if (!s.cert_issuer) delete x.issuer;
      if (!s.cert_date) delete x.date;
      if (!s.cert_link) delete x.url;
      return x;
    });
  }

  if (!s.portfolio_projects) delete r.portfolio_projects;
  if (!s.leadership) delete r.leadership_enterpreneurial_experience;
  if (!s.technical_skills) delete r.technical_skills;
  if (!s.languages) delete r.languages;
  return r;
}

export default function ResumeTemplatePreview({
  templateId,
  sections,
  itemCounts,
}: {
  templateId: number;
  sections: ResumeSections;
  /** Per-profile item counts (0 = Auto); the sample shows that many projects / certifications / leadership items */
  itemCounts?: Partial<ItemCounts>;
}) {
  const [url, setUrl] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [loading, setLoading] = useState(true);
  const urlRef = useRef<string | null>(null);
  const key = JSON.stringify({ templateId, sections, itemCounts });

  useEffect(() => {
    let cancelled = false;
    setLoading(true);
    // Debounce so clicking through checkboxes doesn't re-render the PDF on every click
    const t = setTimeout(async () => {
      try {
        const next = await renderResumePreviewUrl(applySections(sections, itemCounts), templateId);
        if (cancelled) { URL.revokeObjectURL(next); return; }
        if (urlRef.current) URL.revokeObjectURL(urlRef.current);
        urlRef.current = next;
        setUrl(next);
        setError(null);
      } catch (e) {
        if (!cancelled) setError(e instanceof Error ? e.message : "Preview failed");
      } finally {
        if (!cancelled) setLoading(false);
      }
    }, 350);
    return () => { cancelled = true; clearTimeout(t); };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [key]);

  useEffect(() => () => { if (urlRef.current) URL.revokeObjectURL(urlRef.current); }, []);

  return (
    <div className="border border-gray-200 rounded-lg overflow-hidden bg-gray-50">
      <div className="flex items-center justify-between px-3 py-2 border-b border-gray-200 bg-white">
        <p className="text-sm font-medium text-gray-900">Preview</p>
        <div className="flex items-center gap-2 text-xs text-gray-500">
          {loading && <Loader2 className="w-3.5 h-3.5 animate-spin" />}
          Sample data (John Doe)
        </div>
      </div>
      {error ? (
        <p className="p-4 text-sm text-red-600">Could not render preview: {error}</p>
      ) : url ? (
        <iframe
          title="Resume template preview"
          src={`${url}#toolbar=0&navpanes=0&view=FitH`}
          className="w-full bg-white"
          style={{ height: "min(1100px, 80vh)" }}
        />
      ) : (
        <div className="flex items-center justify-center text-sm text-gray-500" style={{ height: 400 }}>
          <Loader2 className="w-5 h-5 animate-spin mr-2" /> Rendering preview…
        </div>
      )}
    </div>
  );
}
