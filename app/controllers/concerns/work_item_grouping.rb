module WorkItemGrouping
  private

  def flatten_with_children(items)
    items.flat_map { |item| subtree_rows(item, 0) }
  end

  def subtree_rows(item, depth)
    rows = [{ item: item, depth: depth }]
    item.children.each do |child|
      rows.concat(subtree_rows(child, depth + 1))
    end
    rows
  end

  def group_into_stacks(entries)
    stacks = []
    entries.each do |entry|
      if entry[:depth] == 0
        stacks << [entry]
      else
        stacks.last << entry
      end
    end
    stacks
  end
end
