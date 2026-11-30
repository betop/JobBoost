/** Small badge for the admin-only profile tag (renders nothing when the tag is empty) */
export default function ProfileTagBadge({ tag, className = "" }: { tag?: string | null; className?: string }) {
  const t = (tag || "").trim();
  if (!t) return null;
  return (
    <span
      title="Profile tag (only visible to admins)"
      className={`inline-flex items-center px-2 py-0.5 rounded-full text-xs font-medium bg-amber-50 text-amber-800 border border-amber-200 whitespace-nowrap ${className}`}
    >
      {t}
    </span>
  );
}
