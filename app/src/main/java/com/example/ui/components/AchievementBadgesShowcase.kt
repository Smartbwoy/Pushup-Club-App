package com.example.ui.components

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Bolt
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.EmojiEvents
import androidx.compose.material.icons.filled.FitnessCenter
import androidx.compose.material.icons.filled.LocalFireDepartment
import androidx.compose.material.icons.filled.Lock
import androidx.compose.material.icons.filled.MilitaryTech
import androidx.compose.material.icons.filled.Verified
import androidx.compose.material.icons.filled.WorkspacePremium
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import com.example.R
import com.example.data.model.AchievementBadge
import com.example.data.model.BadgeTier
import com.example.ui.theme.AquaBlue
import com.example.ui.theme.BadgeBronze
import com.example.ui.theme.BadgeGold
import com.example.ui.theme.BadgePlatinum
import com.example.ui.theme.BadgeSilver
import com.example.ui.theme.CardSurface
import com.example.ui.theme.CardSurfaceElevated
import com.example.ui.theme.DarkSurface
import com.example.ui.theme.NeonGreen
import com.example.ui.theme.TextGray
import com.example.ui.theme.TextMuted
import com.example.ui.theme.TextWhite

@Composable
fun AchievementBadgesShowcase(
    badges: List<AchievementBadge>,
    modifier: Modifier = Modifier,
    showLockedBadges: Boolean = true,
    onBadgeClick: ((AchievementBadge) -> Unit)? = null
) {
    val earnedCount = remember(badges) { badges.count { it.isEarned } }
    val visibleBadges = remember(badges, showLockedBadges) {
        if (showLockedBadges) badges else badges.filter { it.isEarned }
    }
    var selectedBadge by remember { mutableStateOf<AchievementBadge?>(null) }

    Card(
        modifier = modifier
            .fillMaxWidth()
            .testTag("achievement_badges_showcase"),
        colors = CardDefaults.cardColors(containerColor = CardSurface),
        shape = RoundedCornerShape(20.dp),
        border = BorderStroke(
            width = 1.dp,
            color = if (earnedCount > 0) BadgeGold.copy(alpha = 0.28f) else Color.White.copy(alpha = 0.08f)
        )
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically
            ) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    Box(
                        modifier = Modifier
                            .size(34.dp)
                            .background(
                                color = if (earnedCount > 0) BadgeGold.copy(alpha = 0.16f) else CardSurfaceElevated,
                                shape = CircleShape
                            ),
                        contentAlignment = Alignment.Center
                    ) {
                        Icon(
                            imageVector = Icons.Default.EmojiEvents,
                            contentDescription = null,
                            tint = if (earnedCount > 0) BadgeGold else TextMuted,
                            modifier = Modifier.size(18.dp)
                        )
                    }
                    Text(
                        text = stringResource(R.string.achievement_badges_title),
                        fontSize = 13.sp,
                        fontWeight = FontWeight.Black,
                        color = TextWhite,
                        letterSpacing = 0.8.sp
                    )
                }

                Box(
                    modifier = Modifier
                        .background(
                            color = if (earnedCount > 0) NeonGreen.copy(alpha = 0.15f) else DarkSurface,
                            shape = RoundedCornerShape(10.dp)
                        )
                        .padding(horizontal = 10.dp, vertical = 4.dp)
                        .testTag("earned_badges_count_pill")
                ) {
                    Text(
                        text = stringResource(R.string.achievement_badges_count, earnedCount, badges.size),
                        fontSize = 10.sp,
                        fontWeight = FontWeight.Black,
                        color = if (earnedCount > 0) NeonGreen else TextGray
                    )
                }
            }

            if (earnedCount == 0) {
                Text(
                    text = stringResource(R.string.achievement_badges_empty_hint),
                    fontSize = 12.sp,
                    color = TextGray,
                    lineHeight = 16.sp,
                    modifier = Modifier.testTag("earned_badges_empty_hint")
                )
            }

            if (visibleBadges.isNotEmpty()) {
                LazyRow(
                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                    contentPadding = PaddingValues(end = 4.dp),
                    modifier = Modifier
                        .fillMaxWidth()
                        .testTag("achievement_badges_row")
                ) {
                    items(visibleBadges, key = { it.id }) { badge ->
                        AchievementBadgeMedalCard(
                            badge = badge,
                            onClick = {
                                onBadgeClick?.invoke(badge)
                                selectedBadge = badge
                            }
                        )
                    }
                }
            }
        }
    }

    val activeBadge = selectedBadge
    if (activeBadge != null) {
        AchievementBadgeDetailDialog(
            badge = activeBadge,
            onDismiss = { selectedBadge = null }
        )
    }
}

@Composable
private fun AchievementBadgeMedalCard(
    badge: AchievementBadge,
    onClick: () -> Unit
) {
    val tierColor = badgeTierColor(badge.tier)
    val statusDescription = if (badge.isEarned) {
        "${badge.title}, ${badge.tier.label} badge earned. ${badge.criteria}"
    } else {
        "${badge.title}, locked, ${badge.currentValue} of ${badge.targetValue} ${badge.unit}. ${badge.criteria}"
    }

    Surface(
        modifier = Modifier
            .width(138.dp)
            .heightIn(min = 156.dp)
            .clip(RoundedCornerShape(16.dp))
            .clickable(onClick = onClick)
            .testTag("badge_card_${badge.id}")
            .semantics { contentDescription = statusDescription },
        color = if (badge.isEarned) CardSurfaceElevated else DarkSurface,
        shape = RoundedCornerShape(16.dp),
        border = BorderStroke(
            width = if (badge.isEarned) 1.5.dp else 1.dp,
            color = if (badge.isEarned) tierColor.copy(alpha = 0.65f) else Color.White.copy(alpha = 0.06f)
        )
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(12.dp)
                .alpha(if (badge.isEarned) 1f else 0.72f),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text(
                    text = badge.tier.label,
                    fontSize = 9.sp,
                    fontWeight = FontWeight.Black,
                    color = if (badge.isEarned) tierColor else TextMuted,
                    letterSpacing = 0.6.sp
                )
                Icon(
                    imageVector = if (badge.isEarned) Icons.Default.CheckCircle else Icons.Default.Lock,
                    contentDescription = null,
                    tint = if (badge.isEarned) NeonGreen else TextMuted,
                    modifier = Modifier.size(14.dp)
                )
            }

            Box(
                modifier = Modifier
                    .size(54.dp)
                    .background(
                        brush = if (badge.isEarned) {
                            Brush.radialGradient(
                                colors = listOf(tierColor.copy(alpha = 0.28f), tierColor.copy(alpha = 0.06f))
                            )
                        } else {
                            Brush.radialGradient(
                                colors = listOf(CardSurface, DarkSurface)
                            )
                        },
                        shape = CircleShape
                    )
                    .border(
                        width = if (badge.isEarned) 2.dp else 1.dp,
                        color = if (badge.isEarned) tierColor else Color.White.copy(alpha = 0.12f),
                        shape = CircleShape
                    ),
                contentAlignment = Alignment.Center
            ) {
                Icon(
                    imageVector = badgeIconForKey(badge.iconKey),
                    contentDescription = null,
                    tint = if (badge.isEarned) tierColor else TextMuted,
                    modifier = Modifier.size(26.dp)
                )
            }

            Column(
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(2.dp)
            ) {
                Text(
                    text = badge.title,
                    fontSize = 13.sp,
                    fontWeight = FontWeight.Bold,
                    color = if (badge.isEarned) TextWhite else TextGray,
                    textAlign = TextAlign.Center,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
                Text(
                    text = badge.shortHint,
                    fontSize = 10.sp,
                    color = TextGray,
                    textAlign = TextAlign.Center,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }

            if (badge.isEarned) {
                Box(
                    modifier = Modifier
                        .background(NeonGreen.copy(alpha = 0.16f), RoundedCornerShape(8.dp))
                        .padding(horizontal = 8.dp, vertical = 3.dp)
                ) {
                    Text(
                        text = stringResource(R.string.achievement_badge_earned_status),
                        fontSize = 9.sp,
                        fontWeight = FontWeight.Black,
                        color = NeonGreen
                    )
                }
            } else {
                Column(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(3.dp)
                ) {
                    LinearProgressIndicator(
                        progress = { badge.progressFraction },
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(5.dp)
                            .clip(RoundedCornerShape(3.dp)),
                        color = AquaBlue,
                        trackColor = CardSurface,
                        strokeCap = StrokeCap.Round
                    )
                    Text(
                        text = "${badge.currentValue}/${badge.targetValue}",
                        fontSize = 9.sp,
                        fontWeight = FontWeight.Bold,
                        color = TextMuted
                    )
                }
            }
        }
    }
}

@Composable
private fun AchievementBadgeDetailDialog(
    badge: AchievementBadge,
    onDismiss: () -> Unit
) {
    val tierColor = badgeTierColor(badge.tier)
    Dialog(onDismissRequest = onDismiss) {
        Surface(
            shape = RoundedCornerShape(20.dp),
            color = CardSurfaceElevated,
            border = BorderStroke(
                1.dp,
                if (badge.isEarned) tierColor.copy(alpha = 0.6f) else Color.White.copy(alpha = 0.12f)
            ),
            modifier = Modifier
                .fillMaxWidth()
                .testTag("badge_detail_dialog")
        ) {
            Column(
                modifier = Modifier.padding(22.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                Box(
                    modifier = Modifier
                        .size(72.dp)
                        .background(
                            color = if (badge.isEarned) tierColor.copy(alpha = 0.18f) else DarkSurface,
                            shape = CircleShape
                        )
                        .border(
                            width = 2.dp,
                            color = if (badge.isEarned) tierColor else TextMuted.copy(alpha = 0.4f),
                            shape = CircleShape
                        ),
                    contentAlignment = Alignment.Center
                ) {
                    Icon(
                        imageVector = badgeIconForKey(badge.iconKey),
                        contentDescription = null,
                        tint = if (badge.isEarned) tierColor else TextMuted,
                        modifier = Modifier.size(36.dp)
                    )
                }

                Box(
                    modifier = Modifier
                        .background(
                            color = if (badge.isEarned) NeonGreen.copy(alpha = 0.16f) else DarkSurface,
                            shape = RoundedCornerShape(8.dp)
                        )
                        .padding(horizontal = 10.dp, vertical = 4.dp)
                ) {
                    Text(
                        text = if (badge.isEarned) {
                            "${badge.tier.label} • ${stringResource(R.string.achievement_badge_earned_status)}"
                        } else {
                            "${badge.tier.label} • ${stringResource(R.string.achievement_badge_locked_status)}"
                        },
                        fontSize = 10.sp,
                        fontWeight = FontWeight.Black,
                        color = if (badge.isEarned) NeonGreen else TextGray
                    )
                }

                Text(
                    text = badge.title,
                    fontSize = 20.sp,
                    fontWeight = FontWeight.Black,
                    color = TextWhite,
                    textAlign = TextAlign.Center
                )

                Text(
                    text = badge.criteria,
                    fontSize = 13.sp,
                    color = TextGray,
                    textAlign = TextAlign.Center,
                    lineHeight = 18.sp
                )

                Column(
                    modifier = Modifier.fillMaxWidth(),
                    verticalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    LinearProgressIndicator(
                        progress = { badge.progressFraction },
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(8.dp)
                            .clip(RoundedCornerShape(4.dp)),
                        color = if (badge.isEarned) NeonGreen else AquaBlue,
                        trackColor = DarkSurface,
                        strokeCap = StrokeCap.Round
                    )
                    Text(
                        text = "${badge.currentValue} / ${badge.targetValue} ${badge.unit}",
                        fontSize = 12.sp,
                        fontWeight = FontWeight.Bold,
                        color = if (badge.isEarned) NeonGreen else AquaBlue,
                        modifier = Modifier.align(Alignment.CenterHorizontally)
                    )
                }

                Button(
                    onClick = onDismiss,
                    modifier = Modifier
                        .fillMaxWidth()
                        .heightIn(min = 48.dp)
                        .testTag("badge_detail_close_button"),
                    colors = ButtonDefaults.buttonColors(containerColor = NeonGreen),
                    shape = RoundedCornerShape(12.dp)
                ) {
                    Text(
                        text = stringResource(R.string.achievement_badge_close),
                        color = Color(0xFF003818),
                        fontWeight = FontWeight.Bold
                    )
                }
            }
        }
    }
}

private fun badgeTierColor(tier: BadgeTier): Color = when (tier) {
    BadgeTier.BRONZE -> BadgeBronze
    BadgeTier.SILVER -> BadgeSilver
    BadgeTier.GOLD -> BadgeGold
    BadgeTier.PLATINUM -> BadgePlatinum
}

private fun badgeIconForKey(iconKey: String): ImageVector = when (iconKey) {
    "fire" -> Icons.Default.LocalFireDepartment
    "bolt" -> Icons.Default.Bolt
    "premium" -> Icons.Default.WorkspacePremium
    "medal" -> Icons.Default.MilitaryTech
    "trophy" -> Icons.Default.EmojiEvents
    "fitness" -> Icons.Default.FitnessCenter
    else -> Icons.Default.Verified
}
