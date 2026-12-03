#!/usr/bin/env ruby
# frozen_string_literal: true

# 一键给 iOS 工程装上「桌面小组件 + 实时活动」扩展。
#
# 用法（在仓库根目录、装有 Ruby 的 macOS 上）：
#   ruby tool/ios/add_widget_target.rb
#
# 做的事：
#   1. 新建 Widget Extension target `LanCloudWidget`（iOS 17.0，嵌入 Runner.app/PlugIns）
#   2. 把 ios/LanCloudWidget/*.swift 与 ios/Shared/UyouActivityAttributes.swift 加入该 target
#   3. Runner target 加入 ios/Runner/UyouBridge.swift，并打开编译条件 UYOU_WIDGET
#   4. 两个 target 都挂上 App Group 权限（group.com.lancloud.lancloud）
#
# 脚本是幂等的：重复执行不会重复建 target。想撤销就直接在 Xcode 里删掉
# LanCloudWidget target，并把 UYOU_WIDGET 从 Runner 的编译条件里去掉。

require 'xcodeproj'

IOS_DIR = ENV['IOS_DIR'] || File.expand_path('../../ios', __dir__)
PROJECT_PATH = File.join(IOS_DIR, 'Runner.xcodeproj')
APP_GROUP = 'group.com.lancloud.lancloud'

unless File.exist?(PROJECT_PATH)
  abort "找不到 #{PROJECT_PATH}"
end

project = Xcodeproj::Project.open(PROJECT_PATH)
main = project.targets.find { |t| t.name == 'Runner' }
abort '找不到 Runner target' unless main

# ---------- 文件引用 ----------
# 注意：new_file 的路径要相对它所在的 group，否则会被拼成 Runner/Runner/x.swift。
def file_ref(group, name)
  group.files.find { |f| f.path == name } || group.new_file(name)
end

shared_group = project.main_group.find_subpath('Shared', true)
shared_group.path = 'Shared' if shared_group.path.nil? || shared_group.path.empty?
attrs_ref = file_ref(shared_group, 'UyouActivityAttributes.swift')

widget_group = project.main_group.find_subpath('LanCloudWidget', true)
widget_group.path = 'LanCloudWidget' if widget_group.path.nil? || widget_group.path.empty?
widget_refs = %w[LanCloudWidgetBundle.swift UyouHomeWidget.swift UyouLiveActivity.swift].map do |name|
  file_ref(widget_group, name)
end
# Info.plist / entitlements 只需要在磁盘上存在，这里登记一下方便在 Xcode 里看到。
file_ref(widget_group, 'Info.plist')
file_ref(widget_group, 'LanCloudWidget.entitlements')

runner_group = project.main_group.find_subpath('Runner', false)
bridge_ref = file_ref(runner_group, 'UyouBridge.swift')
file_ref(runner_group, 'Runner.entitlements')

# ---------- Widget target ----------
widget = project.targets.find { |t| t.name == 'LanCloudWidget' }
if widget
  puts '· LanCloudWidget 已存在，跳过创建'
else
  widget = project.new_target(:app_extension, 'LanCloudWidget', :ios, '17.0')
  widget.add_file_references(widget_refs)
  widget.add_file_references([attrs_ref])
  puts '· 已创建 LanCloudWidget target'
end

widget.build_configurations.each do |config|
  s = config.build_settings
  s['PRODUCT_BUNDLE_IDENTIFIER'] = 'com.lancloud.lancloud.LanCloudWidget'
  s['PRODUCT_NAME'] = '$(TARGET_NAME)'
  s['INFOPLIST_FILE'] = 'LanCloudWidget/Info.plist'
  s['CODE_SIGN_ENTITLEMENTS'] = 'LanCloudWidget/LanCloudWidget.entitlements'
  s['IPHONEOS_DEPLOYMENT_TARGET'] = '17.0'
  s['SWIFT_VERSION'] = '5.0'
  s['TARGETED_DEVICE_FAMILY'] = '1,2'
  s['SKIP_INSTALL'] = 'YES'
  s['GENERATE_INFOPLIST_FILE'] = 'NO'
  s['MARKETING_VERSION'] = '26.1.0'
  s['CURRENT_PROJECT_VERSION'] = '260100306'
  s['LD_RUNPATH_SEARCH_PATHS'] = '$(inherited) @executable_path/Frameworks @executable_path/../../Frameworks'
  s['APPLICATION_EXTENSION_API_ONLY'] = 'YES'
  s['CODE_SIGN_STYLE'] = 'Automatic'
end

# ---------- Runner 侧 ----------
main.add_file_references([bridge_ref]) unless main.source_build_phase.files.any? { |f| f.file_ref == bridge_ref }
main.add_file_references([attrs_ref]) unless main.source_build_phase.files.any? { |f| f.file_ref == attrs_ref }

main.build_configurations.each do |config|
  s = config.build_settings
  s['CODE_SIGN_ENTITLEMENTS'] = 'Runner/Runner.entitlements'
  conditions = (s['SWIFT_ACTIVE_COMPILATION_CONDITIONS'] || '$(inherited)').to_s
  unless conditions.include?('UYOU_WIDGET')
    s['SWIFT_ACTIVE_COMPILATION_CONDITIONS'] = "#{conditions} UYOU_WIDGET".strip
  end
end

# ---------- 把 .appex 嵌进 Runner ----------
copy_phase = main.copy_files_build_phases.find { |p| p.name == 'Embed Foundation Extensions' }
unless copy_phase
  copy_phase = main.new_copy_files_build_phase('Embed Foundation Extensions')
  copy_phase.symbol_dst_subfolder_spec = :plug_ins
end
unless copy_phase.files.any? { |f| f.file_ref == widget.product_reference }
  build_file = copy_phase.add_file_reference(widget.product_reference)
  build_file.settings = { 'ATTRIBUTES' => ['RemoveHeadersOnCopy'] }
end
main.add_dependency(widget) unless main.dependencies.any? { |d| d.target == widget }

# 顺序很关键：Embed 阶段必须排在 Flutter 的 "Thin Binary" 之前，
# 否则 Xcode 会报 “Cycle inside Runner; building could produce unreliable results”。
thin = main.build_phases.find { |p| p.respond_to?(:name) && p.name == 'Thin Binary' }
if thin
  phases = main.build_phases
  phases.delete(copy_phase)
  index = phases.index(thin) || phases.length
  phases.insert(index, copy_phase)
end

project.save
puts "· 完成：#{project.targets.map(&:name).join(' / ')}"
puts "· App Group 记得在 Xcode 的 Signing & Capabilities 里换成你自己的（当前写的是 #{APP_GROUP}）"
