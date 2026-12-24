module ApplicationHelper
  def initials_for(name)
    name.to_s.split.first(2).map { |word| word.first }.join.upcase.presence || "OM"
  end

  def admin_nav_link_class(path, exact: false)
    active = current_page?(path) || (!exact && request.path.start_with?(path))
    base = "inline-flex shrink-0 items-center gap-1.5 border-b-2 px-2.5 py-2 text-sm font-medium transition-colors"
    if active
      "#{base} border-primary text-primary"
    else
      "#{base} border-transparent text-accent hover:border-base-300 hover:text-base-content"
    end
  end
end
