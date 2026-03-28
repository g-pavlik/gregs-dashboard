require "test_helper"

class ProjectTest < ActiveSupport::TestCase
  test "requires name" do
    project = Project.new(path: "/work/test", main_branch: "master")
    assert_not project.valid?
    assert_includes project.errors[:name], "can't be blank"
  end

  test "requires path" do
    project = Project.new(name: "Test", main_branch: "master")
    assert_not project.valid?
    assert_includes project.errors[:path], "can't be blank"
  end

  test "requires main_branch" do
    project = Project.new(name: "Test", path: "/work/test", main_branch: "")
    assert_not project.valid?
    assert_includes project.errors[:main_branch], "can't be blank"
  end

  test "valid with all required fields" do
    project = Project.new(name: "Test", path: "/work/test", main_branch: "master")
    assert project.valid?
  end

  test "current returns first or initializes with defaults" do
    assert_equal 0, Project.count
    project = Project.current
    assert_equal "My Project", project.name
    assert_equal "master", project.main_branch
    assert project.new_record?
  end

  test "current returns existing project" do
    Project.create!(name: "Existing", path: "/work/existing", main_branch: "main")
    project = Project.current
    assert_equal "Existing", project.name
    assert_not project.new_record?
  end
end
